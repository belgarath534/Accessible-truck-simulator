import Foundation
import SimCore

/// The menus beyond the main menu, ported from the iPhone's SwiftUI views (MenuViews.swift and friends).
/// Each screen is a list of items; the Windows app shows them as headings, text, buttons and name fields.
enum Screen: Equatable {
    case garage(GarageTab), upgrades(String), paint(String), horns
    case company, driver(UUID), trails, achievements, stats, whatsNew, credits, duelSetup, duelPlay, race, raceSetup(Bool), raceLobby

    enum GarageTab: String { case trucks, vehicles, extras }

    static func named(_ name: String) -> Screen? {
        switch name {
        case "garage": return .garage(.trucks)
        case "company": return .company
        case "trails": return .trails
        case "achievements": return .achievements
        case "stats": return .stats
        case "whatsNew": return .whatsNew
        case "credits": return .credits
        case "duel": return .duelSetup
        case "duelPlay": return .duelPlay
        case "race": return .race
        default: return nil
        }
    }
}

/// Collects one screen's items and what each does.
final class MenuBuilder {
    var title = ""
    var items: [[String: Any]] = []
    var actions: [Int: () -> Void] = [:]
    var fields: [Int: (String) -> Void] = [:]

    private func add(_ kind: String, _ label: String, hint: String = "", extra: [String: Any] = [:]) -> Int {
        var item: [String: Any] = ["kind": kind, "label": tr(label), "id": items.count]
        if !hint.isEmpty { item["hint"] = tr(hint) }
        item.merge(extra) { a, _ in a }
        items.append(item)
        return items.count - 1
    }

    func text(_ s: String) { _ = add("text", s) }
    func header(_ s: String) { _ = add("header", s) }
    func button(_ label: String, hint: String = "", _ action: @escaping () -> Void) {
        actions[add("button", label, hint: hint)] = action
    }
    func link(_ label: String, hint: String = "", to screen: Screen) {
        actions[add("link", label, hint: hint)] = { Menus.shared.push(screen) }
    }
    /// A pick-one list (the iPhone's pickers): options are (value, text).
    func choice(_ label: String, options: [(String, String)], selected: String, set: @escaping (String) -> Void) {
        fields[add("choice", label, extra: ["value": selected,
                                            "options": options.map { ["value": $0.0, "text": tr($0.1)] }])] = set
    }

    func field(_ label: String, current: String?, save: @escaping (String) -> Void) {
        fields[add("field", label, hint: "Up to \(CareerState.maxNameLength) letters. Leave it empty for no name.",
                   extra: ["value": current ?? ""])] = save
    }
}

final class Menus {
    static let shared = Menus()
    private var stack: [Screen] = []
    private var built = MenuBuilder()
    /// What the last choice did, shown and said like the iPhone's alerts.
    private var message: String?
    /// A drive a menu started (a trail).
    var startDrive: [String: Any]?

    private var career: CareerStore { Bridge.shared.career }
    private var settings: AppSettings { Bridge.shared.settings }
    private var phrases: Phrases { Phrases(units: settings.units) }

    func open(_ screen: Screen) -> [String: Any] {
        stack = [screen]
        return reply()
    }

    func push(_ screen: Screen) { stack.append(screen) }

    func back() -> [String: Any] {
        stack.removeLast()
        return stack.isEmpty ? ["closed": true] : reply()
    }

    func choose(_ index: Int) -> [String: Any] {
        let before = stack.count
        built.actions[index]?()
        return reply(newScreen: stack.count != before)
    }

    func setField(_ index: Int, _ value: String) -> [String: Any] {
        built.fields[index]?(value)
        return reply()
    }

    private func reply(newScreen: Bool = false) -> [String: Any] {
        guard let screen = stack.last else { return ["closed": true] }
        built = MenuBuilder()
        build(screen, built)
        var out: [String: Any] = ["title": tr(built.title), "items": built.items, "newScreen": newScreen, "depth": stack.count]
        if let message { out["message"] = tr(message) }
        message = nil
        if let startDrive { out["startDrive"] = startDrive }
        startDrive = nil
        return out
    }

    // MARK: Screens

    private func build(_ screen: Screen, _ b: MenuBuilder) {
        switch screen {
        case let .garage(tab): garage(tab, b)
        case let .upgrades(id): upgrades(TruckSpec.withID(id), b)
        case let .paint(id): paintShop(TruckSpec.withID(id), b)
        case .horns: hornShop(b)
        case .company: company(b)
        case let .driver(id): driver(id, b)
        case .trails: trails(b)
        case .achievements: achievements(b)
        case .stats: stats(b)
        case .whatsNew: whatsNew(b)
        case .credits: credits(b)
        case .duelSetup: duelSetup(b)
        case .duelPlay: duelPlay(b)
        case .race: raceMenu(b)
        case let .raceSetup(street): raceSetup(street, b)
        case .raceLobby: raceLobby(b)
        }
    }

    private func garage(_ tab: Screen.GarageTab, _ b: MenuBuilder) {
        b.title = "Garage"
        let titles: [(Screen.GarageTab, String)] = [(.trucks, "Trucks"), (.vehicles, "Cars and Bikes"), (.extras, "Extras")]
        for (t, name) in titles {
            b.button(t == tab ? "\(name), selected" : name, hint: "Tab") { [unowned self] in
                stack[stack.count - 1] = .garage(t)
            }
        }
        b.text("Bank: \(Phrases.money(career.money))")
        let list: [TruckSpec]
        switch tab {
        case .trucks:
            b.text("Trucks haul freight from town to town. Buy one to drive it, or give it to a driver for your company.")
            list = TruckSpec.catalog + [.towTruck]
        case .vehicles:
            b.text("Cars, bikes and four-wheelers run courier jobs: parcels, documents, pizza and more. Pickups carry bigger loads. Each has its own horn.")
            list = TruckSpec.vehicles
        case .extras:
            b.link("Horn Shop", hint: "Your horn: \(career.state.horn.title). Train, ship and musical horns for every truck.", to: .horns)
            if career.state.hasChains {
                b.text("Snow chains: yours. They go on by themselves when it snows.")
            } else {
                b.button("Buy Snow Chains for \(Phrases.money(CareerState.chainsPrice))") { [unowned self] in
                    switch career.buyChains() {
                    case .bought: message = "Snow chains bought. They fit every truck and go on by themselves when it snows: much better grip, but a top speed of \(phrases.units.speed(DrivingSession.chainsSpeed)) \(phrases.units.speedUnitSpoken)."
                    case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more."
                    case .alreadyOwned: break
                    }
                }
            }
            list = []
        }
        for truck in list {
            let title = truck.price == 0 ? truck.name : "\(truck.name), \(Phrases.money(truck.price))"
            b.header(career.state.nickname(for: truck).map { "\($0): \(title)" } ?? title)
            b.text(phrases.truck(career.upgraded(truck)))
            if let model = truck.makeAndModel { b.text("Make and model: \(model).") }
            if career.state.owns(truck) {
                let capacity = career.upgraded(truck).fuelCapacityLiters
                let percent = Int((career.state.fuelLiters(for: truck) / capacity * 100).rounded())
                let fillCost = career.state.yardFillCost(for: truck)
                b.text("\(truck.isElectric ? "Battery" : "Fuel"): \(percent) percent.")
                if fillCost > 0 {
                    b.button("\(truck.isElectric ? "Charge" : "Fill Up") at the Yard for \(Phrases.money(fillCost))", hint: "Truck stops on the road are cheaper.") { [unowned self] in
                        let full = career.fillAtYard(truck)
                        let what = truck.isElectric ? "Battery full" : "Tank full"
                        message = full ? "\(what). \(Phrases.money(career.money)) left in the bank."
                                       : "Not enough money to fill up completely. Got what you could afford."
                    }
                }
                b.field("Name this truck", current: career.state.nickname(for: truck)) { [unowned self] name in
                    career.setNickname(name, for: truck)
                }
                let condition = Int(career.state.condition(of: truck).rounded())
                b.text("Condition: \(condition) percent." + (condition < 50 ? " Worn: it's lost some power, and tires blow out more often." : ""))
                if career.state.serviceCost(truck) > 0 {
                    b.button("Service It for \(Phrases.money(career.state.serviceCost(truck)))", hint: "Back to 100 percent: full power and fewer blowouts. Miles and crashes wear trucks down.") { [unowned self] in
                        message = career.service(truck)
                            ? "Serviced: the \(truck.name) is like new. \(Phrases.money(career.money)) left in the bank."
                            : "Not enough money for a service."
                    }
                }
                b.link("Upgrades", hint: "Engine, brakes, tires and fuel tank for the \(truck.name).", to: .upgrades(truck.id))
                b.link("Paint Shop", hint: "Now: \(career.state.paint(of: truck).description). Colors and designs.", to: .paint(truck.id))
            }
            if let driver = career.driver(using: truck) { b.text("\(driver.name) drives this truck for your company.") }
            if career.truck.id == truck.id {
                b.text("You're driving this one.")
            } else if career.state.owns(truck) {
                b.button("Drive This \(truck.kind.noun.capitalized)") { [unowned self] in
                    career.select(truck)
                    message = "You're now driving the \(truck.name)."
                }
            } else {
                b.button("Buy for \(Phrases.money(truck.price))", hint: career.money >= truck.price
                         ? "You'll start driving it right away." : "You need \(Phrases.money(truck.price - career.money)) more.") { [unowned self] in
                    switch career.buy(truck) {
                    case .bought: message = "You bought the \(truck.name) and you're driving it now. \(Phrases.money(career.money)) left in the bank."
                    case .alreadyOwned: career.select(truck)
                    case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more. Deliver jobs to earn it."
                    }
                }
            }
            b.button("Hear the Engine") { [unowned self] in preview(career.upgraded(truck)) }
        }
    }

    /// The engine preview: the Windows app revs this vehicle's engine for a few seconds.
    private func preview(_ truck: TruckSpec) {
        let s = truck.sound
        Out.shared.command("preview", ["recorded": s.recorded, "loopFile": s.loopFile ?? "", "electric": s.electric,
                                       "idleRPM": truck.idleRPM, "maxRPM": truck.maxRPM, "cylinders": truck.cylinders,
                                       "pitch": s.pitch, "roughness": s.roughness, "turbo": s.turbo, "bark": s.bark, "lope": s.lope])
    }

    private func upgrades(_ truck: TruckSpec, _ b: MenuBuilder) {
        b.title = "Upgrades: \(truck.name)"
        let levels = career.state.upgradeLevels(for: truck)
        b.text("Bank: \(Phrases.money(career.money))")
        b.button("Hear the Engine") { [unowned self] in preview(career.upgraded(truck)) }
        for kind in UpgradeKind.allCases {
            let level = levels[kind]
            b.header("\(kind.name), level \(level)")
            b.text("Level \(level) of \(UpgradeKind.maxLevel). \(kind.effect).")
            if let price = kind.price(after: level) {
                b.button("Upgrade to level \(level + 1) for \(Phrases.money(price))",
                         hint: career.money >= price ? "" : "You need \(Phrases.money(price - career.money)) more.") { [unowned self] in
                    switch career.buyUpgrade(kind, for: truck) {
                    case let .upgraded(level): message = "\(kind.name) upgraded to level \(level). \(Phrases.money(career.money)) left in the bank."
                    case .maxed: message = "\(kind.name) is already fully upgraded."
                    case .notOwned: message = "Buy the \(truck.name) first."
                    case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more."
                    }
                }
            } else {
                b.text("Fully upgraded.")
            }
        }
    }

    private func paintShop(_ truck: TruckSpec, _ b: MenuBuilder) {
        b.title = "Paint Shop: \(truck.name)"
        let job = career.state.paint(of: truck)
        b.text("Bank: \(Phrases.money(career.money))")
        b.text("Your \(truck.name) is \(job.description).")
        b.text("Paint is just for looks: it shows on the driving screen, and the garage tells you how your \(truck.kind.noun) looks. Going back to the factory paint, or taking a design off, is free.")
        func result(_ r: CareerState.PurchaseResult, done: String) {
            switch r {
            case .bought: message = "\(done) Your \(truck.name) is now \(career.state.paint(of: truck).description). \(Phrases.money(career.money)) left in the bank."
            case .alreadyOwned: break
            case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more."
            }
        }
        b.header("Colors")
        for color in PaintColor.allCases where job.color != color {
            b.button(color.price == 0 ? color.title : "\(color.title), \(Phrases.money(color.price))") { [unowned self] in
                result(career.paint(truck, color: color), done: "Painted \(color.spoken ?? "in the factory paint").")
            }
        }
        b.header("Designs")
        for design in PaintDesign.allCases where job.design != design {
            b.button(design.price == 0 ? design.title : "\(design.title), \(Phrases.money(design.price))", hint: design.detail) { [unowned self] in
                result(career.paint(truck, design: design), done: design == .none ? "Design taken off." : "\(design.title) added.")
            }
        }
    }

    private func hornShop(_ b: MenuBuilder) {
        b.title = "Horn Shop"
        b.text("Bank: \(Phrases.money(career.money))")
        b.text("Your horn: \(career.state.horn.title).")
        b.text("A horn fits every truck you own. Honk with H on the keyboard or B on a controller.")
        for horn in Horn.allCases {
            b.header(horn.price == 0 ? horn.title : "\(horn.title), \(Phrases.money(horn.price))")
            b.text(horn.detail)
            b.button("Hear It") { Out.shared.command("effect", ["name": horn.soundFile, "volume": 0.8, "pan": 0, "menu": true]) }
            if career.state.horn == horn {
                b.text("Your trucks have this horn.")
            } else if career.state.ownsHorn(horn) {
                b.button("Use This Horn") { [unowned self] in
                    career.selectHorn(horn)
                    message = "Your trucks now have the \(horn.title.lowercased())."
                }
            } else {
                b.button("Buy for \(Phrases.money(horn.price))") { [unowned self] in
                    switch career.buyHorn(horn) {
                    case .bought: message = "You bought the \(horn.title.lowercased()). It's on your trucks now. \(Phrases.money(career.money)) left in the bank."
                    case .alreadyOwned: career.selectHorn(horn)
                    case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more."
                    }
                }
            }
        }
    }

    private func company(_ b: MenuBuilder) {
        b.title = "Company"
        career.refreshDrivers()
        b.text("Bank: \(Phrases.money(career.money))")
        b.field("Company name", current: career.state.companyName) { [unowned self] in career.setCompanyName($0) }
        b.button(career.state.autoTow ? "Auto tow: on" : "Auto tow: off",
                 hint: "When a driver's truck breaks down, a tow is sent for \(Phrases.money(Driver.towCost)) automatically, so they keep working. Only when you have the money.") { [unowned self] in
            career.setAutoTow(!career.state.autoTow)
            message = career.state.autoTow ? "Auto tow on." : "Auto tow off."
        }
        b.text("Drivers deliver jobs in your trucks and earn money for the company, even while the game is closed, for up to 8 hours at a time. Each driver needs a truck other than the one you drive.")
        b.header("Your drivers")
        if career.state.drivers.isEmpty { b.text("No drivers yet. Hire one below.") }
        for driver in career.state.drivers {
            b.link("\(driver.name), \(driver.stars). \(Menus.status(driver))", hint: "Rename, change their truck, or let them go.", to: .driver(driver.id))
        }
        b.header("Drivers looking for work")
        for candidate in career.state.candidates {
            b.text(phrases.driver(candidate))
            b.button("Hire \(candidate.name) for \(Phrases.money(candidate.hireFee))") { [unowned self] in
                switch career.hire(candidate) {
                case .hired:
                    if let hired = career.state.drivers.last, let truckID = hired.truckID {
                        message = "You hired \(candidate.name). They're out on the road in the \(TruckSpec.withID(truckID).name)."
                    } else {
                        message = "You hired \(candidate.name). They're waiting for a truck: every truck you own is already in use, by you or your drivers. Buy another truck in the Garage, and give it to them here."
                    }
                case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more."
                case .notACandidate: break
                }
            }
        }
        b.text("Better drivers cost more to hire but deliver faster. You still earn the most by driving yourself.")
        b.header("Depots")
        for town in WorldMap.standard.towns where town.id != CareerState.homeTown {
            if career.state.hasDepot(in: town.id) {
                b.text("\(town.name): your depot.")
            } else {
                b.button("Buy a Depot in \(town.name): \(Phrases.money(CareerState.depotPrice))") { [unowned self] in
                    switch career.buyDepot(in: town.id) {
                    case .bought: message = "You own a depot in \(town.name) now. \(Phrases.money(career.money)) left in the bank."
                    case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more. The bank can lend you some."
                    case .alreadyOwned: break
                    }
                }
            }
        }
        b.text("At your depots, fuel at the yard costs half, and jobs leaving that town pay 10 percent more.")
        b.header("Bank")
        if career.state.loanOwed > 0 {
            b.text("You owe the bank \(Phrases.money(career.state.loanOwed)). 15 percent of each delivery's pay goes to the bank until it's paid.")
            b.button("Pay Off the Loan" + (career.money < career.state.loanOwed ? ": Pay What You Can" : "")) { [unowned self] in
                let paid = career.repayLoan()
                message = career.state.loanOwed == 0 ? "Loan paid off! Paid \(Phrases.money(paid))."
                                                     : "Paid \(Phrases.money(paid)). You still owe \(Phrases.money(career.state.loanOwed))."
            }
        } else {
            for amount in career.state.loanOptions {
                b.button("Borrow \(Phrases.money(amount))", hint: "You pay back \(Phrases.money(Int(Double(amount) * 1.1))), 15 percent of each delivery's pay.") { [unowned self] in
                    if career.takeLoan(amount) {
                        message = "The bank lent you \(Phrases.money(amount)). You owe \(Phrases.money(career.state.loanOwed)), paid back from your deliveries."
                    }
                }
            }
        }
        b.text("Loans cost 10 percent interest. Bigger loans open up as your reputation grows.")
    }

    static func status(_ driver: Driver) -> String {
        if let town = driver.brokeDownIn { return "Broken down near \(town)." }
        if driver.raiseRequest != nil { return "Asking for a raise." }
        guard let truckID = driver.truckID else { return "Waiting for a truck." }
        return "Driving the \(TruckSpec.withID(truckID).name)."
    }

    private func driver(_ id: UUID, _ b: MenuBuilder) {
        b.title = "Driver"
        guard let driver = career.state.drivers.first(where: { $0.id == id }) else {
            b.text("This driver no longer works for your company.")
            return
        }
        b.text(phrases.driver(driver))
        if let truckID = driver.truckID {
            b.text("Driving the \(TruckSpec.withID(truckID).name). \(driver.jobsDone) jobs delivered, \(Phrases.money(driver.earned)) earned.")
        } else {
            b.text("Waiting for a truck. \(driver.jobsDone) jobs delivered, \(Phrases.money(driver.earned)) earned.")
        }
        b.field("Rename \(driver.name)", current: driver.name) { [unowned self] in career.renameDriver(driver, to: $0) }
        if let town = driver.brokeDownIn {
            if driver.stuckUntil != nil {
                b.text("\(driver.name) is broken down near \(town), waiting for a repair.")
            } else {
                b.text("\(driver.name) called on the radio: their truck broke down near \(town).")
                b.button("Send a Tow: \(Phrases.money(Driver.towCost))", hint: "\(driver.name) is back on the road right away.") { [unowned self] in
                    message = career.sendTow(driver)
                        ? "The tow is on its way. \(driver.name) is back on the road. \(Phrases.money(career.money)) left in the bank."
                        : "Not enough money for a tow. You need \(Phrases.money(Driver.towCost))."
                }
                b.button("Let Them Wait", hint: "Free, but \(driver.name) can't work for two hours.") { [unowned self] in career.letWait(driver) }
            }
        }
        if let raise = driver.raiseRequest {
            b.text("\(driver.name) has the experience to become a \(driver.skill + 1)-star driver and asks for a raise of \(Phrases.money(raise)). Answer within \(driver.deliveriesUntilQuit ?? Driver.patience) more deliveries, or they may quit.")
            b.button("Give \(driver.name) the Raise: \(Phrases.money(raise))") { [unowned self] in
                switch career.giveRaise(driver) {
                case let .promoted(stars): message = "\(driver.name) is now a \(stars)-star driver! Faster deliveries, more money for the company."
                case let .notEnoughMoney(short): message = "You need \(Phrases.money(short)) more for that raise."
                case .noRequest: break
                }
            }
            b.button("Not Now", hint: "They keep working as they are and ask again after \(Driver.patience) more deliveries.") { [unowned self] in career.declineRaise(driver) }
        } else if let needed = Driver.deliveriesForRaise(skill: driver.skill) {
            b.text("\(max(0, needed - driver.jobsDone)) more deliveries until \(driver.name) can move up a star.")
        }
        for truck in career.state.freeTrucks {
            b.button("Give \(driver.name) the \(truck.name)") { [unowned self] in career.assign(driver, to: truck) }
        }
        if driver.truckID != nil {
            b.button("Park \(driver.name)'s truck", hint: "They stop working until you give them a truck again.") { [unowned self] in career.assign(driver, to: nil) }
        }
        b.button("Let \(driver.name) go", hint: "The hiring fee isn't refunded.") { [unowned self] in
            career.fire(driver)
            message = "\(driver.name) doesn't work for your company anymore."
            stack.removeLast()
        }
    }

    private func trails(_ b: MenuBuilder) {
        b.title = "Trails"
        let onFourWheeler = TruckSpec.withID(career.state.selectedTruck).kind == .fourWheeler
        if !onFourWheeler {
            b.text(career.state.owns(.fourWheeler)
                   ? "Trails are for the four-wheeler. Choose it in the Garage's Cars and Bikes tab, then come back."
                   : "Trails are for the four-wheeler. Buy one in the Garage's Cars and Bikes tab for \(Phrases.money(TruckSpec.fourWheeler.price)).")
        }
        for trail in Trail.all {
            b.header(trail.name)
            b.text(trail.summary)
            b.text("Target time \(Duel.clock(trail.targetTime)). Prize \(Phrases.money(trail.prize)), or half over the target time.")
            if let best = career.state.trailBest[trail.id] { b.text("Your best time: \(Duel.clock(best)).") }
            if onFourWheeler {
                b.button("Ride \(trail.name)") { [unowned self] in startDrive = ["mode": "trail", "id": trail.id] }
            }
        }
    }

    private func achievements(_ b: MenuBuilder) {
        b.title = "Achievements"
        let earned = Achievement.allCases.filter { career.state.has($0) }
        b.text("\(earned.count) of \(Achievement.allCases.count) earned.")
        b.header("Earned")
        for a in earned { b.text("\(a.title), earned. \(a.detail)") }
        b.header("Not yet")
        for a in Achievement.allCases where !career.state.has(a) { b.text("\(a.title), not yet earned. \(a.detail)") }
    }

    private func stats(_ b: MenuBuilder) {
        b.title = "Career Stats"
        for line in career.state.statsLines(units: settings.units) { b.text(line) }
        b.header("This week")
        b.text(career.state.raceStatus())
        b.text(career.state.streakDays > 0
               ? "Daily streak: \(career.state.streakDays) day\(career.state.streakDays == 1 ? "" : "s")."
               : "No daily streak yet. Deliver a load today to start one.")
    }

    private func whatsNew(_ b: MenuBuilder) {
        b.title = "What's New"
        for version in Changelog.versions {
            b.header(version.heading)
            for item in version.items { b.text(item) }
        }
    }

    private func credits(_ b: MenuBuilder) {
        b.title = "Credits"
        b.header("Music")
        b.text("Menu theme and radio songs were made for Accessible Truck Sim with ElevenLabs Music.")
        b.header("Voices")
        b.text("The dispatcher, the radio DJ and the CB truckers speak with Piper, an open-source voice maker, using the public-domain voices Kristin and Joe. In Turkish they speak with voices made with ElevenLabs.")
        b.header("Sound")
        b.text("Engine, starter, shutdown and air brake sounds were made with ElevenLabs Sound Effects. Road noise, rumble strips, lane guidance beeps and indicator clicks are generated live in the game.")
        b.header("Windows version")
        b.text("Built with Electron. The game itself is the same Swift code as the iPhone version, running as WebAssembly with SwiftWasm.")
    }

    // MARK: Duel Mode (DuelViews.swift)

    private var duelNames: [String] = ["Player 1", "Player 2", "Player 3", "Player 4"]
    private var duelPlayers = 2
    private var duelFrom = ""
    private var duelTo = ""
    private var duelCargo = Cargo.catalog[0].name
    private(set) var duel: Duel?

    private func duelJob() -> DeliveryJob? {
        guard let cargo = Cargo.catalog.first(where: { $0.name == duelCargo }), duelTo != duelFrom else { return nil }
        return Duel.makeJob(from: duelFrom, to: duelTo, cargo: cargo)
    }

    private func duelSetup(_ b: MenuBuilder) {
        b.title = "Duel Mode"
        let towns = WorldMap.standard.towns
        if duelFrom.isEmpty { duelFrom = career.state.currentTown }
        if duelTo.isEmpty || duelTo == duelFrom { duelTo = towns.first { $0.id != duelFrom }?.id ?? "" }
        b.header("Players")
        b.choice("Players", options: (2...Duel.maxPlayers).map { ("\($0)", "\($0) players") }, selected: "\(duelPlayers)") { [unowned self] in
            duelPlayers = Int($0) ?? 2
        }
        for i in 0..<duelPlayers {
            b.field("Player \(i + 1) name", current: duelNames[i]) { [unowned self] name in
                let clean = name.trimmingCharacters(in: .whitespaces)
                duelNames[i] = clean.isEmpty ? "Player \(i + 1)" : clean
            }
        }
        b.text("Everyone drives on this computer, one after another.")
        b.header("Route")
        b.choice("From", options: towns.map { ($0.id, $0.name) }, selected: duelFrom) { [unowned self] in duelFrom = $0 }
        b.choice("To", options: towns.filter { $0.id != duelFrom }.map { ($0.id, $0.name) }, selected: duelTo) { [unowned self] in duelTo = $0 }
        b.choice("Cargo", options: Cargo.catalog.map { ($0.name, $0.name) }, selected: duelCargo) { [unowned self] in duelCargo = $0 }
        if let job = duelJob() { b.text("Distance: \(settings.units.distance(job.distance)).") }
        b.button("Start Duel") { [unowned self] in
            guard let job = duelJob() else { return }
            var rng = SystemRandomNumberGenerator()
            let weather: Weather = settings.weather ? Holiday.weather(using: &rng, date: Date()) : .clear
            duel = Duel(job: job, players: Array(duelNames.prefix(duelPlayers)), seed: UInt64.random(in: 1...UInt64.max), weather: weather)
            push(.duelPlay)
        }
        b.text("Same route, same traffic, same weather for everyone. The clock starts when you start moving and stops at the drop-off. Fastest time wins, and each crash adds \(Int(Duel.crashPenalty)) seconds. Uses the truck you drive in the Garage, in new condition with a full tank. Nothing is paid or saved to your career.")
    }

    private func duelPlay(_ b: MenuBuilder) {
        b.title = "Duel"
        guard let duel else { b.text("No duel yet."); return }
        if let player = duel.current {
            b.text("Pass the keyboard to \(player.name).")
            b.text("Player \(duel.turn + 1) of \(duel.players.count). \(duel.job.cargo.name) from \(duel.job.originName ?? "") to \(duel.job.destinationName ?? "").")
            if let best = duel.standings.first, let total = best.total { b.text("Time to beat: \(Duel.clock(total)), by \(best.name).") }
            b.button("Start \(player.name)'s Turn") { [unowned self] in
                DuelResults.shared.last = nil
                startDrive = ["mode": "duel"]
            }
            if !duel.standings.isEmpty {
                b.header("So far")
                for (i, entry) in duel.standings.enumerated() { b.text("\(i + 1). " + Duel.line(entry)) }
            }
        } else {
            b.header("Results")
            b.text(duel.winner.map { "\($0.name) wins!" } ?? (duel.standings.contains { $0.total != nil } ? "It's a tie!" : "Nobody finished."))
            for (i, entry) in duel.standings.enumerated() { b.text("\(i + 1). " + Duel.line(entry)) }
            b.button("Rematch, Same Route", hint: "Same players and route, new traffic.") { [unowned self] in
                self.duel = Duel(job: duel.job, players: duel.players.map(\.name), seed: UInt64.random(in: 1...UInt64.max), weather: duel.weather)
            }
            b.button("New Duel") { [unowned self] in stack.removeLast() }
        }
    }

    /// The DriveMode for the current player's turn.
    func duelTurn() -> DriveMode? {
        guard let duel, duel.current != nil else { return nil }
        return .duel(DuelTurn(job: duel.job, seed: duel.seed, weather: duel.weather, player: duel.turn,
                              intro: duel.turnIntro(units: settings.units)))
    }

    /// After a turn: record it, and come back to the duel screen (with the results, said, when it's over).
    func finishDuelTurn() -> [String: Any] {
        guard var d = duel, !d.isOver else { return reply() }
        let r = DuelResults.shared.last
        d.record(time: r?.time ?? 0, crashes: r?.crashes ?? 0, delivered: r?.delivered ?? false)
        DuelResults.shared.last = nil
        duel = d
        if d.isOver { message = d.spokenResults }
        if stack.last != .duelPlay { stack = [.duelSetup, .duelPlay] }
        return reply(newScreen: true)
    }

    // MARK: Races against Robo Rick (RaceViews.swift; online races need Game Center, so they're iPhone only)

    private var raceFrom = ""
    private var raceTo = ""
    private var raceCargo = Cargo.catalog[0].name
    private var raceLevel = RaceBot.Level.normal
    private(set) var raceBot: RaceBot?
    private(set) var raceSetupValue: RaceSetup?
    private(set) var raceStreet = false
    private var raceMine: DuelResults.Result?
    private var raceOutcome: RaceOutcome?

    private func raceMenu(_ b: MenuBuilder) {
        b.title = "Race"
        b.text("Online races with a friend need Game Center, so they're on the iPhone version. Here you can race \(RaceBot.name), the computer driver. No internet needed.")
        b.header("Practice")
        b.link("Race \(RaceBot.name)", hint: "A practice race against a computer driver.", to: .raceSetup(false))
        b.header("Street Race")
        let kind = TruckSpec.withID(career.state.selectedTruck).kind
        if kind == .sportsCar || kind == .motorcycle {
            b.link("Street Race against \(RaceBot.name)", hint: "\(RaceBot.name) brings his fastest car.", to: .raceSetup(true))
        } else {
            b.text("Street races are for the sports car and the motorcycle. Buy one in the Garage's Cars and Bikes tab, and drive it.")
        }
        if career.state.streetRacesWon > 0 { b.text("Street races won: \(career.state.streetRacesWon).") }
    }

    private func raceSetup(_ street: Bool, _ b: MenuBuilder) {
        b.title = street ? "Street Race" : "Practice Race"
        let towns = WorldMap.standard.towns
        if raceFrom.isEmpty { raceFrom = career.state.currentTown }
        if raceTo.isEmpty || raceTo == raceFrom { raceTo = towns.first { $0.id != raceFrom }?.id ?? "" }
        b.choice("From", options: towns.map { ($0.id, $0.name) }, selected: raceFrom) { [unowned self] in raceFrom = $0 }
        b.choice("To", options: towns.filter { $0.id != raceFrom }.map { ($0.id, $0.name) }, selected: raceTo) { [unowned self] in raceTo = $0 }
        if !street {
            b.choice("Cargo", options: Cargo.catalog.map { ($0.name, $0.name) }, selected: raceCargo) { [unowned self] in raceCargo = $0 }
            b.choice("\(RaceBot.name)'s speed", options: RaceBot.Level.allCases.map { ($0.rawValue, $0.name) }, selected: raceLevel.rawValue) { [unowned self] in
                raceLevel = RaceBot.Level(rawValue: $0) ?? .normal
            }
        } else {
            b.text("\(RaceBot.name) drives a tuned street car this time: much faster than his truck, and he never crashes. You'll need to stay near the top of your speed. Each crash adds 15 seconds.")
        }
        b.button(street ? "Start Street Race" : "Start Practice Race") { [unowned self] in
            guard raceTo != raceFrom else { return }
            var rng = SystemRandomNumberGenerator()
            var setup = RaceSetup(from: raceFrom, to: raceTo, cargoName: street ? "Documents" : raceCargo,
                                  seed: UInt64.random(in: 1...UInt64.max), weather: .clear)
            setup.weather = settings.weather ? Holiday.weather(using: &rng, date: Date()) : .clear
            let length = setup.job?.distance ?? 5_000
            raceBot = street ? RaceBot(streetRace: length, seed: setup.seed) : RaceBot(routeLength: length, level: raceLevel, seed: setup.seed)
            raceSetupValue = setup
            raceStreet = street
            raceMine = nil
            raceOutcome = nil
            push(.raceLobby)
        }
    }

    private func raceLobby(_ b: MenuBuilder) {
        b.title = raceStreet ? "Street Race" : "Practice Race"
        guard let setup = raceSetupValue, let job = setup.job else { return }
        if let mine = raceMine {
            switch raceOutcome {
            case .won: b.text("You won!")
            case .lost: b.text("\(RaceBot.name) won.")
            case .tie: b.text("It's a tie!")
            case nil: b.text("You left the race.")
            }
            var me = Duel.Entry(name: "You")
            me.time = mine.time; me.crashes = mine.crashes; me.delivered = mine.delivered
            b.text(mine.delivered ? Duel.line(me) : "You left the race.")
            if let r = raceBot?.state, r.finished {
                var rick = Duel.Entry(name: RaceBot.name)
                rick.time = r.drivingTime; rick.crashes = r.crashes; rick.delivered = true
                b.text(Duel.line(rick))
            }
            b.button("Done") { [unowned self] in stack = [.race] }
            return
        }
        b.text("Ready to race \(RaceBot.name)!")
        b.text("\(job.cargo.name) from \(job.originName ?? "") to \(job.destinationName ?? ""), \(settings.units.distance(job.distance)).")
        b.text("You both drive the same route. Your clock starts when you start moving. Each crash adds 15 seconds.")
        b.button("Start Race") { [unowned self] in
            DuelResults.shared.last = nil
            startDrive = ["mode": "race"]
        }
        b.button("Leave") { [unowned self] in stack = [.race] }
    }

    /// The DriveMode for a race against Robo Rick.
    func raceTurn() -> DriveMode? {
        guard let s = raceSetupValue, let job = s.job else { return nil }
        let name = RaceBot.name
        let intro = raceStreet
            ? "Street race against \(name), from \(job.originName ?? "") to \(job.destinationName ?? ""), \(settings.units.distance(job.distance)). He's fast and he never crashes. Fastest time wins, and each crash adds 15 seconds. You'll hear his car when it's near, and I'll tell you who's ahead."
            : "Practice race against \(name). \(job.cargo.name) from \(job.originName ?? "") to \(job.destinationName ?? ""), \(settings.units.distance(job.distance)). Fastest time wins, and each crash adds 15 seconds. The other truck is on the road with you: you'll hear it when it's near, and I'll tell you who's ahead."
        return .duel(DuelTurn(job: job, seed: s.seed, weather: s.weather, player: 0, intro: intro, raceRival: name))
    }

    /// Each frame of a race: Robo Rick drives on.
    func tickRace(dt: Double, started: Bool) -> RivalState? {
        guard raceBot != nil else { return nil }
        return raceBot!.update(dt: dt, started: started)
    }

    /// After the race: Robo Rick finishes his drive, and the result is decided and said.
    func finishRace() -> [String: Any] {
        let mine = DuelResults.shared.last ?? .init(time: 0, crashes: 0, delivered: false)
        DuelResults.shared.last = nil
        raceMine = mine
        if mine.delivered, raceBot != nil {
            var guardSteps = 0
            while !(raceBot!.state.finished) && guardSteps < 20_000 { _ = raceBot!.update(dt: 1, started: true); guardSteps += 1 }
        }
        if let rival = raceBot?.state {
            raceOutcome = mine.delivered ? RaceOutcome.decide(myTime: mine.time, myCrashes: mine.crashes, iFinished: true, rival: rival) : .lost
        }
        if raceOutcome == .won {
            if raceStreet {
                career.recordStreetRaceWin(topSpeed: mine.topSpeed, vehicle: TruckSpec.withID(career.state.selectedTruck).kind)
            } else {
                career.recordRaceWin()
            }
        }
        switch raceOutcome {
        case .won: message = "You won!"
        case .lost: message = mine.delivered ? "\(RaceBot.name) won." : "You left the race."
        case .tie: message = "It's a tie!"
        case nil: break
        }
        if stack.last != .raceLobby { stack = [.race, .raceLobby] }
        return reply(newScreen: true)
    }
}
