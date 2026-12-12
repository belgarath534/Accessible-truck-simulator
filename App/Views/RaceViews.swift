import SimCore
import SwiftUI

/// Online Race: race a friend over the internet with a room code, or practice against the bot.
struct RaceMenuView: View {
    @EnvironmentObject private var career: CareerStore

    var body: some View {
        List {
            Section {
                SVNavLink("Create a Race", hint: "Pick the route and get a room code to give your friend.", font: .title2.bold()) { RaceSetupView(mode: .create) }
                SVNavLink("Join a Race", hint: "Enter the room code your friend gave you.", font: .title2) { RaceJoinView() }
            } header: {
                SVHeader("Race a friend")
            } footer: {
                SVText("You both drive the same route at the same time, each in your own truck. The game tells you who's ahead, and when the other truck is near you can hear it, pass it, or bump into it. Fastest time wins, and each crash adds 15 seconds. Both players need Game Center and an internet connection.")
            }
            Section {
                SVNavLink("Race \(RaceBot.name)", hint: "A practice race against a computer driver. No internet needed.") { RaceSetupView(mode: .practice) }
            } header: {
                SVHeader("Practice")
            }
            Section {
                if streetVehicle {
                    SVNavLink("Street Race against \(RaceBot.name)", hint: "\(RaceBot.name) brings his fastest car. No internet needed.", font: .title2) { RaceSetupView(mode: .street) }
                } else {
                    SVText("Street races are for the sports car and the motorcycle. Buy one in the Garage's Cars and Bikes tab, and drive it.")
                }
            } header: {
                SVHeader("Street Race")
            } footer: {
                if career.state.streetRacesWon > 0 { SVText("Street races won: \(career.state.streetRacesWon).") }
            }
            if career.state.racesWon > 0 {
                Section { SVText("Online races won: \(career.state.racesWon).") }
            }
        }
        .navigationTitle("Online Race")
        .svScreen("Online Race")
    }

    /// Street races need the sports car or the motorcycle.
    private var streetVehicle: Bool {
        let kind = TruckSpec.withID(career.state.selectedTruck).kind
        return kind == .sportsCar || kind == .motorcycle
    }
}

/// Picks the route (and the bot's level for practice), then opens the lobby.
struct RaceSetupView: View {
    enum Mode { case create, practice, street }
    let mode: Mode

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var career: CareerStore
    @State private var from = ""
    @State private var to = ""
    @State private var cargoName = Cargo.catalog[0].name
    @State private var level = RaceBot.Level.normal
    @State private var link: RaceLink?

    private var towns: [MapNode] { WorldMap.standard.towns }

    var body: some View {
        Form {
            SVSection("Route") {
                SVPicker("From", selection: $from, options: towns.map { ($0.id, $0.name) })
                SVPicker("To", selection: $to, options: towns.filter { $0.id != from }.map { ($0.id, $0.name) })
                if mode != .street {
                    SVPicker("Cargo", selection: $cargoName, options: Cargo.catalog.map { ($0.name, $0.name) })
                }
                if let job = setup?.job { SVText("Distance: \(settings.units.distance(job.distance)).") }
            }
            if mode == .practice {
                Section {
                    SVPicker("\(RaceBot.name)'s speed", selection: $level, options: RaceBot.Level.allCases.map { ($0, $0.name) })
                } footer: {
                    SVText("Easy and Normal drive slower and crash once on the way. Hard is fast and never crashes.")
                }
            }
            if mode == .street {
                Section {
                    SVText("\(RaceBot.name) drives a tuned street car this time: much faster than his truck, and he never crashes. You'll need to stay near the top of your speed. Each crash adds 15 seconds.")
                }
            }
            Section {
                SVButton(mode == .create ? "Create Race" : mode == .street ? "Start Street Race" : "Start Practice Race") { start() }
                    .font(.title2.bold())
                    .disabled(setup?.job == nil)
            }
        }
        .navigationTitle(mode == .create ? "Create a Race" : mode == .street ? "Street Race" : "Practice Race")
        .svScreen(mode == .create ? "Create a Race" : mode == .street ? "Street Race" : "Practice Race")
        .onAppear {
            if from.isEmpty { from = career.state.currentTown }
            if to.isEmpty || to == from { to = towns.first { $0.id != from }?.id ?? "" }
        }
        .navigationDestination(item: Binding(get: { link.map(LinkBox.init) }, set: { link = $0?.link })) { box in
            RaceLobbyView(link: box.link) { link = nil }
        }
    }

    private var setup: RaceSetup? {
        guard to != from, !from.isEmpty else { return nil }
        return RaceSetup(from: from, to: to, cargoName: mode == .street ? "Documents" : cargoName, seed: 0, weather: .clear)
    }

    private func start() {
        guard var s = setup else { return }
        var rng = SystemRandomNumberGenerator()
        s.seed = UInt64.random(in: 1...UInt64.max)
        s.weather = settings.weather ? Holiday.weather(using: &rng, date: Date()) : .clear
        switch mode {
        case .create: link = RaceLink(code: RaceCode.random(), creator: true, setup: s)
        case .practice: link = RaceLink(practice: s, level: level)
        case .street: link = RaceLink(street: s)
        }
    }
}

/// So a race link can drive a navigation destination.
struct LinkBox: Hashable {
    let link: RaceLink
    static func == (a: LinkBox, b: LinkBox) -> Bool { a.link === b.link }
    func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(link)) }
}

struct RaceJoinView: View {
    @State private var text = ""
    @State private var link: RaceLink?
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            Section {
                TextField("Room code", text: $text)
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .modifier(SVItemModifier(label: "Room code", value: text.isEmpty ? "empty" : text,
                                             hint: "The four numbers your friend got when they created the race. Double tap to type.",
                                             role: "text field", traits: [],
                                             activate: { focused = true; SelfVoice.shared.startedTyping() }, increment: nil, decrement: nil))
                    .onChange(of: text) { old, new in SelfVoice.shared.echoTyping(old: old, new: new, editing: focused) }
                SVButton("Join Race") {
                    if let code = RaceCode.parse(text) { link = RaceLink(code: code, creator: false, setup: nil) }
                }
                .font(.title2.bold())
                .disabled(RaceCode.parse(text) == nil)
            } footer: {
                SVText("Your friend creates the race and tells you the four-number room code. You'll drive the route they picked.")
            }
        }
        .navigationTitle("Join a Race")
        .svScreen("Join a Race")
        .onAppear { focused = true }
        .navigationDestination(item: Binding(get: { link.map(LinkBox.init) }, set: { link = $0?.link })) { box in
            RaceLobbyView(link: box.link) { link = nil }
        }
    }
}

/// Waiting for the other player, the start, and the results.
struct RaceLobbyView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var career: CareerStore
    @ObservedObject var link: RaceLink
    let close: () -> Void
    @State private var driving: DriveMode?
    @State private var mine: DuelResults.Result?
    @State private var announcedOutcome = false
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        List {
            Section {
                SVText(headline)
                    .font(.title2.bold())
                    .accessibilityFocused($focused)
                ForEach(details, id: \.self) { SVText($0) }
            }
            Section {
                if link.phase == .ready {
                    SVButton("Start Race") { startDriving() }
                        .font(.title2.bold())
                }
                SVButton(link.phase == .finished ? "Done" : "Leave") {
                    link.leave()
                    close()
                }
            }
        }
        .navigationTitle(link.isStreet ? "Street Race" : link.isPractice ? "Practice Race" : "Online Race")
        .navigationBarBackButtonHidden(true)
        .svScreen(link.isStreet ? "Street Race" : link.isPractice ? "Practice Race" : "Online Race")
        .onAppear {
            if !link.isPractice { link.findMatch() }
            focusSoon()
        }
        .onChange(of: link.phase) { _, _ in
            focusSoon()
            if SelfVoice.shared.isActive { SelfVoice.announce(headline) }
        }
        .onChange(of: outcome) { _, new in
            guard let new, !announcedOutcome else { return }
            announcedOutcome = true
            if new == .won {
                if link.isStreet {
                    career.recordStreetRaceWin(topSpeed: mine?.topSpeed ?? 0, vehicle: TruckSpec.withID(career.state.selectedTruck).kind)
                } else {
                    career.recordRaceWin()
                }
            }
            SelfVoice.announce(headline)
        }
        .fullScreenCover(item: $driving, onDismiss: {
            mine = DuelResults.shared.last
            link.endRace()
        }) { mode in
            DrivingScreen(settings: settings, career: career, drive: mode) { driving = nil }
        }
    }

    private var outcome: RaceOutcome? {
        guard let mine, let rival = link.rival else { return nil }
        if !mine.delivered { return .lost }
        return RaceOutcome.decide(myTime: mine.time, myCrashes: mine.crashes, iFinished: true, rival: rival)
    }

    private var headline: String {
        let name = link.rivalName
        switch link.phase {
        case .searching:
            return link.creator ? "Your room code is \(RaceCode.spoken(link.code))." : "Looking for race \(RaceCode.spoken(link.code))…"
        case .connecting: return "Connecting to \(name)…"
        case .ready: return "Ready to race \(name)!"
        case .racing: return "Racing \(name)…"
        case .finished:
            switch outcome {
            case .won: return "You won!"
            case .lost: return "\(name) won."
            case .tie: return "It's a tie!"
            case nil: return "Waiting for \(name) to finish…"
            }
        case let .failed(message): return message
        }
    }

    private var details: [String] {
        var lines: [String] = []
        switch link.phase {
        case .searching:
            lines.append(link.creator ? "Tell your friend to choose Online Race, Join a Race, and enter this code. Waiting for them to join." : "Waiting for the race to be found. This can take a minute.")
        case .ready:
            if let s = link.setup, let job = s.job {
                lines.append("\(job.cargo.name) from \(job.originName ?? "") to \(job.destinationName ?? ""), \(settings.units.distance(job.distance)).")
            }
            lines.append("You both drive the same route. Your clock starts when you start moving. Each crash adds 15 seconds.")
        case .finished:
            if let mine {
                lines.append(mine.delivered ? Duel.line(entry(name: "You", time: mine.time, crashes: mine.crashes, delivered: true))
                                            : "You left the race.")
            }
            if let r = link.rival {
                if r.finished { lines.append(Duel.line(entry(name: link.rivalName, time: r.drivingTime, crashes: r.crashes, delivered: true))) }
                else if r.quit { lines.append("\(link.rivalName) left the race.") }
                else { lines.append("\(link.rivalName) has \(settings.units.distance(r.remaining)) to go.") }
            }
        default:
            break
        }
        return lines
    }

    private func entry(name: String, time: Double, crashes: Int, delivered: Bool) -> Duel.Entry {
        var e = Duel.Entry(name: name)
        e.time = time
        e.crashes = crashes
        e.delivered = delivered
        return e
    }

    private func startDriving() {
        guard let s = link.setup, let job = s.job else { return }
        DuelResults.shared.last = nil
        let intro = link.isStreet
            ? "Street race against \(link.rivalName), from \(job.originName ?? "") to \(job.destinationName ?? ""), \(settings.units.distance(job.distance)). He's fast and he never crashes. Fastest time wins, and each crash adds 15 seconds. You'll hear his car when it's near, and I'll tell you who's ahead."
            : "\(link.isPractice ? "Practice race" : "Online race") against \(link.rivalName). \(job.cargo.name) from \(job.originName ?? "") to \(job.destinationName ?? ""), \(settings.units.distance(job.distance)). Fastest time wins, and each crash adds 15 seconds. The other truck is on the road with you: you'll hear it when it's near, and I'll tell you who's ahead."
        link.startRace()
        driving = .duel(DuelTurn(job: job, seed: s.seed, weather: s.weather, player: 0, intro: intro, raceRival: link.rivalName))
    }

    private func focusSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focused = true }
    }
}
