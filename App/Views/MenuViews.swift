import SimCore
import StoreKit
import SwiftUI

/// The pages the main menu opens.
enum MenuPage: Hashable {
    case jobBoard, company, garage, race, duel, trails
    case whatsNew, achievements, stats, howToDrive, settings, feedback, credits

    var title: String {
        switch self {
        case .jobBoard: return "Job Board"
        case .company: return "Company"
        case .garage: return "Garage"
        case .race: return "Online Race"
        case .duel: return "Duel Mode"
        case .trails: return "Trail Rides"
        case .whatsNew: return "What's New"
        case .achievements: return "Achievements"
        case .stats: return "Career Stats"
        case .howToDrive: return "How to Drive"
        case .settings: return "Settings"
        case .feedback: return "Send Feedback"
        case .credits: return "Credits"
        }
    }
}

struct MainMenuView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var career: CareerStore
    @State private var drive: DriveMode?
    /// The pages opened from the main menu, so the self-voice can open them too.
    @State private var path = NavigationPath()
    @State private var showingJobs = false
    @State private var driverReport: String?
    /// A new drive picked while a saved drive exists: asks first.
    @State private var replacingSaved: DriveMode?
    /// The main menu itself is showing (not the Garage, Company or another screen on top of it). Achievement
    /// alerts wait for this, so they never knock a screen's own message (like "You hired Rosa") away.
    @State private var atMainMenu = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview

    /// Starts a drive; if there's a saved drive, asks before replacing it (the tutorial never replaces it).
    private func start(_ mode: DriveMode) {
        if career.savedDrive != nil && !mode.isTutorial {
            replacingSaved = mode
        } else {
            drive = mode
        }
    }

    private var savedDriveName: String {
        guard let saved = career.savedDrive else { return "" }
        switch saved.kind {
        case .practice: return "Practice Drive"
        case .freeDrive: return "Free Drive"
        case .job: return saved.job.map { "\($0.cargo.name) to \($0.destinationName ?? "the drop-off")" } ?? "Delivery"
        }
    }

    /// After an update: What's New shows once by itself (not during the welcome setup or screenshots).
    private var showWhatsNew: Bool {
        settings.setupDone && settings.whatsNewSeen != Changelog.current && !ScreenshotMode.isOn && drive == nil
    }

    private var achievementTitle: String {
        career.justUnlocked.count == 1 ? "Achievement Unlocked!" : "\(career.justUnlocked.count) Achievements Unlocked!"
    }

    /// Pays out the drivers' work since last time and tells the player about it.
    private func reportDrivers() {
        guard drive == nil, let report = career.collectDriverEarnings() else { return }
        driverReport = report
    }

    private static let footer = "Jobs go from the town you're in to another town and pay the most, with bonuses for arriving on time, not crashing and a perfect stop. Free Drive roams the map and pays a little for every kilometer. Practice Drive is the practice loop and doesn't pay."

    private var drivingLine: String {
        "Driving: \(career.state.displayName(for: career.truck)). Fuel \(Int((career.fuelLiters / career.truck.fuelCapacityLiters * 100).rounded())) percent."
    }

    /// A big main-menu link, read the same by VoiceOver and the self-voice.
    private func menuLink(_ page: MenuPage, _ hint: String) -> some View {
        NavigationLink(value: page) {
            Text(tr(page.title)).font(.title2)
        }
        .svLink(page.title, hint: hint) { path.append(page) }
    }

    @ViewBuilder private var statusSection: some View {
        Section {
            Text("Bank: \(Phrases.money(career.money))")
                .font(.title2.bold())
                .accessibilityLabel("Bank balance: \(Phrases.money(career.money))")
                .svText("Bank balance: \(Phrases.money(career.money))")
            if career.state.jobsCompleted > 0 {
                Text("Jobs delivered: \(career.state.jobsCompleted)")
                    .svText("Jobs delivered: \(career.state.jobsCompleted)")
            }
            Text("You're in \(career.state.currentTownName). Reputation: \(career.state.reputationLevel.title).")
                .svText("You're in \(career.state.currentTownName). Reputation: \(career.state.reputationLevel.title).")
            if let company = career.state.companyName {
                Text(company).font(.headline).accessibilityAddTraits(.isHeader)
                    .svHeader(company)
            }
            Text(tr(drivingLine))
                .svText(drivingLine)
        }
    }

    @ViewBuilder private var startSections: some View {
        if career.savedDrive != nil {
            Section {
                Button("Continue Your Drive: \(savedDriveName)") { drive = career.prepareResume() }
                    .font(.title2.bold())
                    .keyboardShortcut("r", modifiers: .command)
                    .svButton("Continue Your Drive: \(savedDriveName)", hint: "Picks up your saved drive exactly where you left it.") {
                        drive = career.prepareResume()
                    }
            }
        }
        if !settings.tutorialDone {
            Section {
                Button("Start Here: Tutorial") { drive = .tutorial }
                    .font(.title2.bold())
                    .svButton("Start Here: Tutorial", hint: "A guided first drive that teaches you every control, one step at a time.") {
                        drive = .tutorial
                    }
            }
        }
    }

    @ViewBuilder private var driveSection: some View {
        Section {
            Toggle("Turbo Mode", isOn: $settings.turbo)
                .font(.title3.bold())
                .svToggle("Turbo Mode", isOn: $settings.turbo, hint: "No speed limit, no police, and a bonus for your top speed on jobs and Free Drive. Burns fuel fast. Crashes cut the bonus.")
            NavigationLink(value: MenuPage.jobBoard) {
                Text("Job Board").font(.title2.bold())
            }
            .svLink("Job Board", hint: "Pick a delivery. Jobs pay the most.") { path.append(MenuPage.jobBoard) }
            Button("Free Drive") { start(.freeDrive) }
                .font(.title2)
                .keyboardShortcut("f", modifiers: .command)
                .svButton("Free Drive", hint: "Roam the map from \(career.state.currentTownName) as long as you like. Pays \(Phrases.money(Int(Payout.freeDriveRatePerKm))) per kilometer.") { start(.freeDrive) }
            menuLink(.company, "Hire drivers who deliver for you, even while the game is closed.")
            menuLink(.garage, "Buy trucks, hear their engines and choose which one to drive.")
            menuLink(.race, "Race a friend over the internet with a room code, or practice against a computer driver.")
            menuLink(.duel, "Two to four players on one phone drive the same route. Fastest time wins. No internet needed.")
            menuLink(.trails, "Off-road dirt trails for the four-wheeler, with a prize for a fast time.")
            Button("Practice Drive") { start(.practice) }
                .font(.title2)
                .keyboardShortcut("p", modifiers: .command)
                .svButton("Practice Drive", hint: "One lap of the country road, then stop at the drop-off. No pay.") { start(.practice) }
            if settings.tutorialDone {
                Button("Advanced Tutorial: Newer Features") { drive = .advancedTutorial }
                    .font(.title2)
                    .svButton("Advanced Tutorial: Newer Features", hint: "A guided drive for the newer features: what's around me, truck stops and naps, and the engine brake on a steep hill, plus a quick tour of everything else that's new.") {
                        drive = .advancedTutorial
                    }
                Button("Tutorial") { drive = .tutorial }
                    .font(.title2)
                    .svButton("Tutorial", hint: "The guided first drive again: every control, one step at a time.") { drive = .tutorial }
            }
        } footer: {
            Text(Self.footer).svText(Self.footer)
        }
    }

    @ViewBuilder private var moreSection: some View {
        Section {
            ForEach([MenuPage.whatsNew, .achievements, .stats, .howToDrive, .settings, .feedback, .credits], id: \.self) { page in
                NavigationLink(page.title, value: page)
                    .svLink(page.title) { path.append(page) }
            }
        }
    }

    @ViewBuilder private func page(_ page: MenuPage) -> some View {
        switch page {
        case .jobBoard: JobBoardView { job in start(.job(job)) }
        case .company: CompanyView()
        case .garage: GarageView()
        case .race: RaceMenuView()
        case .duel: DuelSetupView()
        case .trails: TrailsView { trail in start(.trail(trail)) }
        case .whatsNew: WhatsNewView()
        case .achievements: AchievementsView()
        case .stats: CareerStatsView()
        case .howToDrive: ControlsHelpView()
        case .settings: SettingsView()
        case .feedback: FeedbackView()
        case .credits: CreditsView()
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                statusSection
                startSections
                driveSection
                moreSection
            }
            .navigationTitle("Truck Sim")
            .svScreen("Main menu")
            .svNavigationRoutes()
            .navigationDestination(for: MenuPage.self) { page($0) }
            .onAppear { atMainMenu = true }
            .onDisappear { atMainMenu = false }
        }
        .environment(\.svPush, { path.append($0) })
        .sheet(isPresented: Binding(get: { showWhatsNew }, set: { if !$0 { settings.whatsNewSeen = Changelog.current } })) {
            NavigationStack { WhatsNewView { settings.whatsNewSeen = Changelog.current } }
        }
        .onAppear {
            // A brand new player gets the welcome setup instead; What's New starts with the next update.
            if !settings.setupDone && settings.whatsNewSeen.isEmpty { settings.whatsNewSeen = Changelog.current }
            if settings.menuMusic { MusicPlayer.shared.playMenu() }
            reportDrivers()
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { reportDrivers() } }
        .alert(driverReport ?? "", isPresented: Binding(get: { driverReport != nil }, set: { if !$0 { driverReport = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .onChange(of: settings.menuMusic) { _, on in
            if on { MusicPlayer.shared.playMenu() } else if MusicPlayer.shared.mode == .menu { MusicPlayer.shared.stop() }
        }
        .alert(achievementTitle, isPresented: Binding(get: { drive == nil && atMainMenu && !career.justUnlocked.isEmpty },
                                                       set: { if !$0 { career.justUnlocked = [] } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(career.justUnlocked.map { tr($0.title) + ": " + tr($0.detail) }.joined(separator: "\n"))
        }
        .alert("Start a new drive?", isPresented: Binding(get: { replacingSaved != nil },
                                                          set: { if !$0 { replacingSaved = nil } })) {
            Button("Start New Drive", role: .destructive) {
                career.clearSavedDrive()
                drive = replacingSaved
                replacingSaved = nil
            }
            Button("Keep My Saved Drive", role: .cancel) { replacingSaved = nil }
        } message: {
            Text("Your saved drive, \(savedDriveName), will be lost.")
        }
        .fullScreenCover(item: $drive, onDismiss: {
            if settings.menuMusic { MusicPlayer.shared.playMenu() }
            if career.askForRating {
                career.askForRating = false
                // A moment after the menu is back, so it doesn't land on top of the results speech.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { requestReview() }
            }
        }) { mode in
            DrivingScreen(settings: settings, career: career, drive: mode) { drive = nil }
        }
    }
}

struct JobBoardView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var career: CareerStore
    let start: (DeliveryJob) -> Void
    @State private var confirmAbandon = false

    private var phrases: Phrases { Phrases(units: settings.units, electric: career.truck.isElectric) }

    private func fuelText(_ job: DeliveryJob) -> String {
        phrases.fuelCheck(fuelLiters: career.fuelLiters, capacity: career.truck.fuelCapacityLiters, distance: job.distance,
                          cargoKg: job.cargo.massKg * Double(career.truck.trailers), efficiency: career.truck.fuelEfficiency)
    }

    var body: some View {
        List {
            Section {
                if career.truck.trailers > 1 {
                    SVText("You're driving the Road Train: two trailers, so every job carries double the cargo and pays 60 percent more.")
                }
                let level = career.state.reputationLevel
                SVText("Reputation: \(level.title), \(career.state.reputation) points.")
                    .font(.headline)
                if let next = level.next {
                    SVText("\(next.threshold - career.state.reputation) more points to \(next.title). Deliver on time, without crashes, and stop on the mark to earn more.")
                }
                if level < .respected {
                    SVText(level < .reliable ? "Oversize loads and contracts open at Reliable. Hazmat opens at Respected."
                                           : "Hazmat loads open at Respected.")
                }
            }
            Section {
                let challenge = career.state.weeklyChallenge()
                if career.state.weeklyDone() {
                    SVText("Done! You won \(Phrases.money(challenge.prize)) this week. A new challenge starts on Monday.")
                } else {
                    SVText("\(challenge.description) \(career.state.weeklyProgress()) of \(challenge.target) so far. Prize: \(Phrases.money(challenge.prize)). A new challenge starts every Monday.")
                }
            } header: {
                SVHeader("This week's challenge")
            }
            Section {
                SVText(career.state.raceStatus())
                SVText("Daily streak: the first delivery each day pays a bonus, and more for every day in a row, up to \(Phrases.money(CareerState.streakBonus(days: 7))). Your streak: \(career.state.streakDays) day\(career.state.streakDays == 1 ? "" : "s").")
            } header: {
                SVHeader("Race with \(Rival.name)")
            }
            if let mission = career.state.nextStoryMission {
                Section {
                    if mission.from == career.state.currentTown {
                        SVText("\(mission.title) is first on the board. Deliver it on time for a \(Phrases.money(mission.bonus)) story bonus.")
                    } else {
                        SVText("\(mission.title) is waiting for you in \(WorldMap.standard.node(mission.from)?.name ?? "another town"). Drive there with a job or Free Drive to start it.")
                    }
                } header: {
                    SVHeader("Story mission \(mission.id) of \(StoryMission.all.count)")
                }
            } else if let locked = career.state.lockedStoryMission {
                Section {
                    SVText("The next story mission, \(locked.title), opens when you're \(locked.level.title).")
                } header: {
                    SVHeader("Story mission \(locked.id) of \(StoryMission.all.count)")
                }
            }
            if let contract = career.state.contract {
                Section {
                    SVText("\(contract.client): \(contract.cargoName.lowercased()), \(contract.done) of \(contract.total) delivered. Bonus when all are on time: \(Phrases.money(contract.bonus)).")
                    SVText("The contract job is first on the board. A late delivery breaks the contract.")
                    SVButton("Give Up the Contract", role: .destructive, hint: "Costs 15 reputation points.") { confirmAbandon = true }
                } header: {
                    SVHeader("Your contract")
                }
            } else if let offer = career.state.contractOffer {
                Section {
                    SVText("\(offer.client) wants \(offer.total) loads of \(offer.cargoName.lowercased()) delivered, each on time. Bonus: \(Phrases.money(offer.bonus)) on top of the pay.")
                    SVButton("Accept the Contract", hint: "Its first job goes to the top of the board. A late delivery breaks the contract and costs reputation.") { career.acceptContract() }
                } header: {
                    SVHeader("Contract offer")
                }
            }
            Section {
                ForEach(career.jobs) { job in
                    Button {
                        start(job)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(StoryMission.withID(job.storyID).map { "Story: \($0.title). " } ?? "")\(job.contractID != nil ? "Contract: " : "")\(job.cargo.name): \(Phrases.money(job.pay))").font(.headline)
                            Text(tr(phrases.job(job))).font(.subheadline)
                            Text(tr(fuelText(job))).font(.subheadline)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr(phrases.job(job) + " " + fuelText(job)))
                    .svButton(phrases.job(job) + " " + fuelText(job), hint: "Starts this delivery.") { start(job) }
                }
            } header: {
                SVHeader("Available jobs")
            } footer: {
                SVText("Heavy loads accelerate slowly and need more room to brake. Fragile loads are damaged more by crashes. Urgent loads have tighter time limits but pay more.")
            }
            Section {
                let cost = career.state.yardFillCost(for: career.baseTruck)
                let electric = career.truck.isElectric
                SVText("\(electric ? "Battery" : "Fuel"): \(Int((career.fuelLiters / career.truck.fuelCapacityLiters * 100).rounded())) percent.")
                if cost > 0 {
                    SVButton("\(electric ? "Charge" : "Fill Up") at the Yard for \(Phrases.money(cost))", hint: "Truck stops on the road are cheaper.") {
                        _ = career.fillAtYard(career.baseTruck)
                    }
                }
            }
            Section {
                SVButton("Get New Jobs", hint: "Replaces all three jobs with new ones.") { career.refreshBoard() }
            }
        }
        .navigationTitle("Job Board")
        .svScreen("Job Board")
        .confirmationDialog("Give up the contract with \(career.state.contract?.client ?? "this client")? You lose 15 reputation points and the bonus.",
                            isPresented: $confirmAbandon, titleVisibility: .visible) {
            Button("Give Up the Contract", role: .destructive) { career.abandonContract() }
            Button("Keep It", role: .cancel) {}
        }
    }
}

struct ControlsHelpView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        List {
            SVSection("Driving") {
                switch settings.steeringMode {
                case .tilt:
                    SVText("Hold the phone sideways, at any angle: upright, tilted back or flat. Lower the right end to steer right, the left end to steer left. However you hold it when you start the engine counts as straight (and again when you resume from pause), and small tilts you hold without meaning to slowly become the new straight, so the truck doesn't creep across the lane.")
                    SVText("Hold anywhere on the right half of the screen to accelerate. The longer you hold, the harder you press.")
                    SVText("Hold anywhere on the left half of the screen to brake.")
                case .joystick:
                    SVText("Put one finger anywhere and keep it down. Slide up to accelerate, down to brake, left or right to steer. Lift your finger to coast and straighten the wheel.")
                    SVText("Cruise control: once you're at the speed you want, tap once with one finger, even with another finger still steering. The truck holds that speed while you steer, and small slides up or down don't change it. Slide up firmly to go faster for a moment. Tap again, or slide down firmly to brake, to turn it off.")
                }
                SVText("You can change between tilt and joystick steering in Settings.")
            }
            SVSection("Gestures") {
                ForEach(GestureMap.help, id: \.self) { item in
                    VStack(alignment: .leading) {
                        SVText(item.gesture).font(.headline)
                        SVText(item.action)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            SVSection("What you will hear") {
                SVText("The engine gets louder and higher as RPM rises, and you'll hear a hiss on each gear change.")
                SVText("Drifting toward the edge of your lane: soft beeps in that ear, faster and higher the further you drift.")
                SVText("Too far: a rumble strip on that side, with strong vibration. Go further and you leave the road and crash.")
                SVText("Curves are announced ahead of time with a suggested speed. In a curve you must steer, or the truck drifts to the outside.")
                SVText("Speed is called out every 10 kilometers or miles per hour.")
                SVText("On a Practice Drive you hear the distance left at 10, 5, 2 and 1 kilometers. At 400 meters you're told to slow down; stop at the drop-off to finish. The three-finger tap also tells you the distance left, and the pause menu shows how far you've driven, how far is left, your time and crashes.")
            }
            SVSection("Money and jobs") {
                SVText("The Job Board offers three deliveries. Each one tells you the cargo, distance, pay, time limit and weight. Drive to the drop-off and stop there to deliver.")
                SVText("Bonuses: 10 percent for arriving on time, 10 percent for no crashes, and 5 percent for a perfect stop. Being late takes money off, and each crash damages the cargo: 5 percent of the pay, 10 percent for fragile cargo, never more than 40 percent.")
                SVText("Heavy cargo makes the truck slower to speed up and longer to stop, and it burns more fuel.")
                SVText("In the last 150 meters before the drop-off you'll hear a beacon, like a parking sensor: the beeps get faster as you get closer and turn into a steady tone right at the drop-off. Stop there for the perfect-stop bonus. If you go past it, the beeps drop lower.")
                SVText("While driving a job, the three-finger tap tells you the distance and time left. You'll hear reminders at 5 minutes and 1 minute.")
                SVText("Free Drive pays a little for every kilometer. Pause and choose End Drive and Get Paid, or Quit to Main Menu, which also pays. Each crash costs a repair fee.")
            }
            SVSection("The map and GPS") {
                SVText("Seven places: Millbrook, your home yard; Cedar Falls in lumber country, up the mountain Highway 9; Ridgeport, a port town; Ironton, with its mines and steel mill; Bayview, with its farms; Silver Lake, a lake town in the mountains, up Highway 21 from Cedar Falls or Ridge Road from Ridgeport; and Central Junction, where Interstate 40 meets the roads to Ridgeport and Ironton.")
                SVText("Interstate 40 is fast, with a 100 kilometer per hour limit and gentle curves. Country roads are 80 with more curves. Mountain roads are 60 with sharp curves. Towns are 50: you'll hear when you enter and leave them.")
                SVText("On a job, the GPS tells you each turn at 1 kilometer and again at 300 meters. Signal left or right before the junction to turn, or no signal to go straight. Take a wrong turn and the GPS recalculates a new route.")
                SVText("In Free Drive, the GPS lists the choices before each junction. The three-finger tap tells you what's ahead, and a three-finger swipe down tells you what's around you: traffic, deer, hills, weigh stations and the weather.")
                SVText("After a delivery you're in the destination town, and the Job Board shows jobs from there.")
            }
            SVSection("Traffic and lanes") {
                SVText("Roads have two lanes. You drive in the right one. On country and mountain roads the left lane is oncoming traffic; on Interstate 40 the left lane goes your way and is for passing.")
                SVText("You hear each vehicle in 3D: oncoming traffic comes at you on your left, rushes past and fades behind. Drift over the center line with someone coming and they honk, and you'll hear Oncoming traffic, get back in your lane. Hitting them is a crash.")
                SVText("Slower vehicles appear ahead in your lane: you'll hear Slow pickup ahead, with its distance and speed. Slow down behind it, or pass. To pass, signal left and steer into the left lane, then signal right and steer back. On two-lane roads only pass when you can't hear oncoming traffic.")
                SVText("The lane beeps guide you to the lane you mean to be in: your own, or the left lane after you signal left. Traffic can be turned off in Settings.")
            }
            SVSection("Police and speed limits") {
                SVText("Police cars park in every town and along the interstate and country roads. Not every spot has a cop every time. When you pass one you'll hear a police radio crackle.")
                SVText("Go more than 8 kilometers or 5 miles per hour over the limit near a cop and you'll hear the siren and Pull over. Slow down and stop to get your ticket: $100 plus $25 for every kilometer per hour over. If you don't stop within 25 seconds, you're running from the police: the fine goes up every kilometer, and crashing doubles it. Stop to give up, or keep going and you might lose them.")
                SVText("Tickets come off your pay. The dashboard, two-finger double tap, tells you the speed limit where you are.")
            }
            SVSection("Fuel and truck stops") {
                SVText("Fuel stays in your truck between drives. A full tank lasts about an hour of driving. The dashboard, two-finger double tap, says how far your fuel will take you.")
                SVText("Truck stops are on Interstate 40 and the longer country roads, and there are three on the practice loop. When your fuel is under half you'll hear one coming, and the three-finger tap always tells you the distance to the next one.")
                SVText("To fill up: signal right before the truck stop and slow below 50 kilometers or 30 miles per hour as you reach it. Stop at the pump and wait while it fills. Press the gas to leave early.")
                SVText("You're warned at a quarter tank and at 10 percent. If you run out, a tow truck takes you to the next truck stop for $150 and puts in a quarter tank. That costs 2 minutes too. The Job Board tells you if you have enough fuel for each job.")
                SVText("Fuel at truck stops costs less than filling up at your yard in the Garage. Fuel and tow costs come off your pay.")
            }
            SVSection("Four-wheel drive") {
                SVText("The Pickup, the SUV and the Four-Wheeler have four-wheel drive. Switch it in the pause menu, or press 4 on a keyboard. In two-wheel drive the wheels can spin on dirt trails and in rain and snow. Four-wheel drive grips much better there, but it uses 15 percent more fuel and tops out at 100 kilometers or 62 miles per hour.")
            }
            SVSection("Emergency vehicles") {
                SVText("The Police Car, the Ambulance and the Fire Truck have lights and a siren. Turn them on in the pause menu, with the Siren button, or with L on a keyboard. Traffic ahead pulls onto the shoulder and stops so you can get by, and the police won't stop you for speeding.")
            }
            SVSection("Keyboard and controller") {
                SVText(HardwareInput.keyHelp)
                SVText("In the menus: Command R continues a saved drive, Command F starts Free Drive, Command P a Practice Drive. Return resumes from the pause menu. On the results, Command R drives again and Escape goes to the main menu. With VoiceOver, its keyboard commands work everywhere; without it, turn on Full Keyboard Access in your iPhone's Accessibility settings to move through the menus with Tab and the arrow keys.")
                SVText("Controller: right trigger accelerate, left trigger brake, left stick steer, shoulder buttons for signals, A dashboard, X GPS, Y engine, B horn, Menu pause, D-pad up radio on or off, D-pad left and right to change songs, D-pad down what's around me, left stick click for cruise control, or with the manual gearbox, right and left stick clicks to shift up and down.")
                SVText("Controllers that can vibrate rumble with the engine, the rumble strip, bumps and crashes, the same as the phone. Turn vibration off in Settings if you don't want it.")
            }
        }
        .navigationTitle("How to Drive")
        .svScreen("How to Drive")
    }
}

/// Which voice reads the game: the phone's voice, the Voice Pack's Kokoro voice, or VoiceOver itself.
enum ReadingVoice: Hashable { case phone, kokoro, voiceOver }

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var pack = VoicePack.shared

    /// One choice for who reads the game, kept in step with the Speech setting and the Voice Pack switch.
    private var readingVoice: Binding<ReadingVoice> {
        Binding(get: {
            if settings.speechOutput == .voiceOver { return .voiceOver }
            return pack.on && pack.state == .ready ? .kokoro : .phone
        }, set: { choice in
            switch choice {
            case .phone: settings.speechOutput = .gameVoice; pack.on = false
            case .kokoro: settings.speechOutput = .gameVoice; pack.on = true
            case .voiceOver: settings.speechOutput = .voiceOver; pack.on = false
            }
        })
    }

    private var readingOptions: [(ReadingVoice, String)] {
        var o: [(ReadingVoice, String)] = [(.phone, "Phone voice")]
        if pack.state == .ready { o.append((.kokoro, "Kokoro voice: \(pack.voice.name)")) }
        o.append((.voiceOver, "Through VoiceOver"))
        return o
    }

    private static let assistFooter = "Steering assist Low, Medium or High: steering moves the truck sideways, and when you let go the truck eases back to the middle of your lane (most with High). Curves push you toward the outside, so steer into them, harder when you're faster. Leaving the road slowly puts you on the gravel shoulder; leaving it fast is a crash. Off: realistic steering, much harder by ear."
    private static let accessibilityFooter = "Driving buttons work with Voice Control (say \"Tap Faster\"), Switch Control and Full Keyboard Access. Faster and Slower change your speed by 10 and hold it, like cruise control; Steer Left and Steer Right nudge the truck. They turn on by themselves when Switch Control is running. Captions start on if Closed Captions is on in your iPhone's Accessibility settings. The driving screen also follows Larger Text, Increase Contrast and Reduce Motion."
    private static let musicFooter = "While driving, three-finger swipe up turns the radio on or off, and three-finger swipe left or right changes the song. The radio gets quieter whenever the game speaks."
    private static let screenFooter = "Driving is always sideways. Menus, the pause menu and the results can be upright, sideways, or follow how you hold the phone."

    var body: some View {
        Form {
            Section {
                SVPicker("Steering method", selection: $settings.steeringMode,
                         options: [(.tilt, "Tilt the phone"), (.joystick, "One-finger joystick")])
                if settings.steeringMode == .tilt {
                    SVStepper(label: "Tilt for full lock: \(Int(settings.tiltRange)) degrees", value: $settings.tiltRange, range: 10...60, step: 5)
                    SVToggle("Invert tilt", isOn: $settings.invertTilt)
                }
                if settings.steeringMode == .joystick {
                    SVToggle("Cruise control tap", isOn: $settings.cruiseTap,
                             hint: "A one-finger tap holds your speed. Turn it off if you set it by accident. C or Space on a keyboard still works.")
                }
                SVPicker("Steering assist", selection: $settings.assist,
                         options: [(.off, "Off"), (.low, "Low"), (.medium, "Medium"), (.high, "High")])
            } header: {
                SVHeader("Steering")
            }
            Section {
                SVToggle("Traffic", isOn: $settings.traffic, hint: "Other vehicles on the map's roads. The practice loop never has traffic.")
                SVToggle("Radio voices: dispatcher and CB", isOn: $settings.radioVoices, hint: "The dispatcher calls in at the start of jobs, and other truckers talk on the CB radio.")
                if settings.radioVoices {
                    SVSlider("CB and dispatcher volume", value: $settings.radioVoiceVolume, hint: "How loud the dispatcher and the CB truckers are.")
                }
                SVToggle("Places along the road", isOn: $settings.placesAlongRoad,
                         hint: "The game tells you about schools, parks, farms and other places as you drive past them.")
                SVToggle("Dispatch offers in Free Drive", isOn: $settings.freeDriveDispatch,
                         hint: "Every few minutes in Free Drive, the dispatcher offers a quick delivery to the next town, like pizza or groceries. Honk to take it.")
                SVToggle("Back into the loading dock", isOn: $settings.docking, hint: "After stopping at a delivery's drop-off, back the trailer into the dock by ear for a bonus.")
                SVToggle("Deer on the road", isOn: $settings.wildlife, hint: "Deer sometimes step onto country and mountain roads, more at night. Honk to scare them off, or slow down.")
                SVToggle("Tiredness and naps", isOn: $settings.tiredness, hint: "On long drives you get tired, and later start to drift. Stop at a truck stop for a quick nap and a well-rested bonus on your next delivery.")
                SVToggle("Weather", isOn: $settings.weather, hint: "Rain and storms on some drives: slippery roads, rain sounds and a pay bonus. Off means clear skies every time.")
                SVToggle("Lane guidance beeps", isOn: $settings.laneGuidanceTone)
                SVToggle("Call out speed", isOn: $settings.announceSpeed)
                SVToggle("Manual gearbox", isOn: $settings.manualGearbox, hint: "Shift yourself: three-finger swipe right to shift up, left to shift down. X and Z on a keyboard, stick clicks on a controller. Songs move to four-finger swipes.")
                SVToggle("Announce gear changes", isOn: $settings.announceGears)
                SVPicker("Voice that reads the game", selection: readingVoice, options: readingOptions,
                         hint: pack.state == .ready ? "" : "Download the Voice Pack below to add the Kokoro voices.")
                SVNavLink("Voice Pack: a natural voice (Kokoro)", hint: "Download a natural voice that reads the game, and choose from nine voices.") { VoicePackView() }
                SVToggle("Self-voicing when VoiceOver is off", isOn: $settings.selfVoicing, hint: "Play the whole game with VoiceOver off. The game reads its own menus: swipe right and left to move, double tap to choose, two-finger swipe left to go back. Driving works as always.")
                SVToggle("Vibration", isOn: $settings.haptics)
                SVSlider("Game volume", value: $settings.volume)
                SVSlider("Beep volume", value: $settings.beepVolume, hint: "Lane guidance, the drop-off beeps and the backup alarm. Turn it up to hear them over rain and storms.")
                SVSlider("Weather volume", value: $settings.weatherVolume, hint: "Rain, wipers, wet tires and thunder, compared with the rest of the game. Starts at half.")
                SVSlider("Town and background sounds", value: $settings.ambienceVolume, hint: "The sounds of each town, like the Cedar Falls sawmill, plus night, dawn and road works, compared with the rest of the game.")
            } header: {
                SVHeader("Audio and feedback")
            } footer: {
                SVText(Self.assistFooter)
            }
            Section {
                SVToggle("Captions", isOn: $settings.captions, hint: "Shows everything the game says as text on the driving screen.")
                SVToggle("Driving buttons", isOn: $settings.drivingButtons, hint: "Big on-screen buttons for every action: engine, faster, slower, stop, steering, signals, dashboard, GPS, horn and pause.")
            } header: {
                SVHeader("Accessibility")
            } footer: {
                SVText(Self.accessibilityFooter)
            }
            RadioSourceSection()
            Section {
                SVToggle("Music in the menus", isOn: $settings.menuMusic)
                SVToggle("Radio on when you start driving", isOn: $settings.radioOnStart)
                SVSlider("Music volume", value: $settings.musicVolume)
            } header: {
                SVHeader("Music and radio")
            } footer: {
                SVText(Self.musicFooter)
            }
            Section {
                SVText("Game language: \(GameLanguage.name)")
                SVButton("Change Language", hint: "Opens the iPhone Settings for this game, where you can choose English or Türkçe.") {
                    GameLanguage.openSettings()
                }
            } header: {
                SVHeader("Language")
            }
            Section {
                SVPicker("Units", selection: $settings.units, options: [(.metric, "Metric"), (.imperial, "Imperial")])
            } header: {
                SVHeader("Units")
            }
            Section {
                SVPicker("Menus", selection: $settings.menuOrientation, options: MenuOrientation.allCases.map { ($0, $0.label) })
                SVButton("Run the Setup Again", hint: "The welcome screen that asks which settings suit you.") { settings.setupDone = false }
            } header: {
                SVHeader("Screen")
            } footer: {
                SVText(Self.screenFooter)
            }
        }
        .navigationTitle("Settings")
        .svScreen("Settings")
    }
}

struct CreditsView: View {
    var body: some View {
        List {
            SVSection("Music") {
                SVText("Menu theme and radio songs were made for Accessible Truck Sim with ElevenLabs Music.")
            }
            SVSection("Voices") {
                SVText("The dispatcher, the radio DJ and the CB truckers speak with Piper, an open-source voice maker, using the public-domain voices Kristin and Joe. In Turkish they speak with voices made with ElevenLabs.")
            }
            SVSection("Voice Pack") {
                SVText("Kokoro-82M by hexgrad, Apache 2.0 license, run with ONNX Runtime by Microsoft (MIT). Pronunciation by MisakiSwift (Apache 2.0) and MLX by Apple (MIT).")
            }
            SVSection("Sound") {
                SVText("Engine, starter, shutdown and air brake sounds were made with ElevenLabs Sound Effects. Road noise, rumble strips, lane guidance beeps and indicator clicks are generated live in the game.")
            }
        }
        .navigationTitle("Credits")
        .svScreen("Credits")
    }
}

struct GarageView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var career: CareerStore
    @StateObject private var preview = EnginePreview()
    @State private var message: String?
    /// 1.5: the Garage's tabs.
    enum Tab: String, CaseIterable, Identifiable {
        case trucks, vehicles, extras
        var id: String { rawValue }
        var title: String {
            switch self {
            case .trucks: return "Trucks"
            case .vehicles: return "Cars and Bikes"
            case .extras: return "Extras"
            }
        }
        var symbol: String {
            switch self {
            case .trucks: return "truck.box.fill"
            case .vehicles: return "car.fill"
            case .extras: return "wrench.and.screwdriver.fill"
            }
        }
        var list: [TruckSpec] {
            switch self {
            case .trucks: return TruckSpec.catalog + [.towTruck]
            case .vehicles: return TruckSpec.vehicles
            case .extras: return []
            }
        }
    }
    @State private var tab = Tab.trucks

    private var phrases: Phrases { Phrases(units: settings.units) }

    var body: some View {
        List {
            Section {
                tabBar
                SVText("Bank: \(Phrases.money(career.money))")
                switch tab {
                case .trucks:
                    SVText("Trucks haul freight from town to town. Buy one to drive it, or give it to a driver for your company.")
                case .vehicles:
                    SVText("Cars, bikes and four-wheelers run courier jobs: parcels, documents, pizza and more. Pickups carry bigger loads. Each has its own horn.")
                case .extras:
                    SVNavLink("Horn Shop", hint: "Your horn: \(career.state.horn.title). Train, ship and musical horns for every truck.") { HornShopView() }
                    if career.state.hasChains {
                        SVText("Snow chains: yours. They go on by themselves when it snows.")
                    } else {
                        SVButton("Buy Snow Chains for \(Phrases.money(CareerState.chainsPrice))", hint: "For snowy winter days: much better grip and braking, but a top speed of \(phrases.units.speed(DrivingSession.chainsSpeed)) \(phrases.units.speedUnitSpoken).") {
                            switch career.buyChains() {
                            case .bought: announce("Snow chains bought. They fit every truck and go on by themselves when it snows: much better grip, but a top speed of \(phrases.units.speed(DrivingSession.chainsSpeed)) \(phrases.units.speedUnitSpoken).")
                            case let .notEnoughMoney(short): announce("Not enough money. You need \(Phrases.money(short)) more.")
                            case .alreadyOwned: break
                            }
                        }
                    }
                }
            }
            ForEach(tab.list, id: \.id) { truck in
                Section {
                    SVText(phrases.truck(career.upgraded(truck)))
                    if let model = truck.makeAndModel { SVText("Make and model: \(model).") }
                    if career.state.owns(truck) {
                        let capacity = career.upgraded(truck).fuelCapacityLiters
                        let percent = Int((career.state.fuelLiters(for: truck) / capacity * 100).rounded())
                        let fillCost = career.state.yardFillCost(for: truck)
                        SVText("\(truck.isElectric ? "Battery" : "Fuel"): \(percent) percent.")
                        if fillCost > 0 {
                            SVButton("\(truck.isElectric ? "Charge" : "Fill Up") at the Yard for \(Phrases.money(fillCost))", hint: "Truck stops on the road are cheaper.") {
                                let full = career.fillAtYard(truck)
                                let what = truck.isElectric ? "Battery full" : "Tank full"
                                announce(full ? "\(what). \(Phrases.money(career.money)) left in the bank."
                                              : "Not enough money to fill up completely. Got what you could afford.")
                            }
                        }
                        NameField(label: "Name this truck", current: career.state.nickname(for: truck)) { name in
                            career.setNickname(name, for: truck)
                        }
                        let condition = Int(career.state.condition(of: truck).rounded())
                        SVText("Condition: \(condition) percent." + (condition < 50 ? " Worn: it's lost some power, and tires blow out more often." : ""))
                        if career.state.serviceCost(truck) > 0 {
                            SVButton("Service It for \(Phrases.money(career.state.serviceCost(truck)))", hint: "Back to 100 percent: full power and fewer blowouts. Miles and crashes wear trucks down.") {
                                announce(career.service(truck)
                                    ? "Serviced: the \(truck.name) is like new. \(Phrases.money(career.money)) left in the bank."
                                    : "Not enough money for a service.")
                            }
                        }
                        SVNavLink("Upgrades", hint: "Engine, brakes, tires and fuel tank for the \(truck.name).", id: truck.id) { UpgradesView(truck: truck) }
                        SVNavLink("Paint Shop", hint: "Now: \(career.state.paint(of: truck).description). Colors and designs.", id: truck.id) { PaintShopView(truck: truck) }
                    }
                    if let driver = career.driver(using: truck) {
                        SVText("\(driver.name) drives this truck for your company.")
                    }
                    if career.truck.id == truck.id {
                        SVText("You're driving this \(truck.kind.noun).").font(.headline)
                    } else if career.state.owns(truck) {
                        SVButton("Drive This \(truck.kind.noun.capitalized)") {
                            career.select(truck)
                            announce("You're now driving the \(truck.name).")
                        }
                    } else {
                        SVButton("Buy for \(Phrases.money(truck.price))", hint: career.money >= truck.price
                                ? "You'll start driving it right away."
                                : "You need \(Phrases.money(truck.price - career.money)) more.") { buy(truck) }
                    }
                    SVButton(preview.playingTruckID == truck.id ? "Stop Engine" : "Hear the Engine") {
                        if preview.playingTruckID == truck.id { preview.stop() } else { preview.play(career.upgraded(truck), volume: settings.volume) }
                    }
                } header: {
                    let title = truck.price == 0 ? truck.name : "\(truck.name), \(Phrases.money(truck.price))"
                    HStack(spacing: 6) {
                        Text(truck.kind.icon).accessibilityHidden(true)
                        Text(career.state.nickname(for: truck).map { "\($0): \(tr(title))" } ?? tr(title))
                    }
                    .svHeader(career.state.nickname(for: truck).map { "\($0): \(title)" } ?? title)
                }
            }
        }
        .navigationTitle("Garage")
        .svScreen("Garage")
        .onDisappear { preview.stop() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    /// The Garage's tabs: icon buttons in a row, read by VoiceOver as a tab bar ("Trucks, selected, tab 1 of 3").
    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(Array(Tab.allCases.enumerated()), id: \.element) { i, t in
                let on = t == tab
                Button {
                    preview.stop()
                    tab = t
                    SelfVoice.announce("\(t.title). " + (t == .extras
                        ? "The Horn Shop and snow chains."
                        : "\(t.list.count) to choose from."))
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.symbol).font(.title2)
                        Text(tr(t.title)).font(.caption.weight(on ? .bold : .regular))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(on ? Color.accentColor.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: on ? 2 : 1))
                    .foregroundStyle(on ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityHint("Tab \(i + 1) of \(Tab.allCases.count)")
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .modifier(SVItemModifier(label: t.title, value: on ? "selected" : "", hint: "Tab \(i + 1) of \(Tab.allCases.count)",
                                         role: "tab", traits: .button,
                                         activate: {
                                             preview.stop()
                                             tab = t
                                             SelfVoice.announce("\(t.title). " + (t == .extras
                                                 ? "The Horn Shop and snow chains."
                                                 : "\(t.list.count) to choose from."))
                                         }, increment: nil, decrement: nil))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
    }

    private func buy(_ truck: TruckSpec) {
        switch career.buy(truck) {
        case .bought:
            announce("You bought the \(truck.name) and you're driving it now. \(Phrases.money(career.money)) left in the bank.")
        case .alreadyOwned:
            career.select(truck)
        case let .notEnoughMoney(short):
            announce("Not enough money. You need \(Phrases.money(short)) more. Deliver jobs to earn it.")
        }
    }

    private func announce(_ text: String) {
        message = text
    }
}

struct UpgradesView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var career: CareerStore
    @StateObject private var preview = EnginePreview()
    let truck: TruckSpec
    @State private var message: String?

    var body: some View {
        let levels = career.state.upgradeLevels(for: truck)
        List {
            Section {
                SVText("Bank: \(Phrases.money(career.money))")
                SVButton(preview.playingTruckID == truck.id ? "Stop Engine" : "Hear the Engine") {
                    if preview.playingTruckID == truck.id { preview.stop() } else { preview.play(career.upgraded(truck), volume: settings.volume) }
                }
            }
            ForEach(UpgradeKind.allCases, id: \.self) { kind in
                let level = levels[kind]
                Section {
                    SVText("Level \(level) of \(UpgradeKind.maxLevel). \(kind.effect).")
                    if let price = kind.price(after: level) {
                        SVButton("Upgrade to level \(level + 1) for \(Phrases.money(price))", hint: career.money >= price ? "" : "You need \(Phrases.money(price - career.money)) more.") { buy(kind) }
                    } else {
                        SVText("Fully upgraded.").font(.headline)
                    }
                } header: {
                    SVHeader("\(kind.name), level \(level)")
                }
            }
        }
        .navigationTitle("\(truck.name) Upgrades")
        .svScreen("\(truck.name) Upgrades")
        .onDisappear { preview.stop() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func buy(_ kind: UpgradeKind) {
        switch career.buyUpgrade(kind, for: truck) {
        case let .upgraded(level):
            message = "\(kind.name) upgraded to level \(level). \(Phrases.money(career.money)) left in the bank."
        case .maxed:
            message = "\(kind.name) is already fully upgraded."
        case .notOwned:
            message = "Buy the \(truck.name) first."
        case let .notEnoughMoney(short):
            message = "Not enough money. You need \(Phrases.money(short)) more."
        }
    }
}

struct CompanyView: View {
    @EnvironmentObject private var career: CareerStore
    @State private var message: String?
    @State private var confirmFire: Driver?

    var body: some View {
        let phrases = Phrases(units: .metric)
        List {
            Section {
                SVText("Bank: \(Phrases.money(career.money))")
                NameField(label: "Company name", current: career.state.companyName) { career.setCompanyName($0) }
                SVToggle("Auto tow", isOn: Binding(get: { career.state.autoTow }, set: { career.setAutoTow($0) }),
                         hint: "When a driver's truck breaks down, a tow is sent for \(Phrases.money(Driver.towCost)) automatically, so they keep working. Only when you have the money.")
                SVText("Drivers deliver jobs in your trucks and earn money for the company, even while the game is closed, for up to 8 hours at a time. Each driver needs a truck other than the one you drive. You can rename any of your drivers, and new drivers never share a first or last name with someone you've already hired.")
            }
            SVSection("Your drivers") {
                if career.state.drivers.isEmpty {
                    SVText("No drivers yet. Hire one below.")
                }
                ForEach(career.state.drivers) { driver in
                    SVNavLink("\(driver.name), \(driver.stars). \(DriverView.status(driver))",
                              hint: "Rename, change their truck, or let them go.", id: driver.id.uuidString) {
                        DriverView(driverID: driver.id)
                    }
                }
            }
            Section {
                ForEach(career.state.candidates) { candidate in
                    VStack(alignment: .leading, spacing: 6) {
                        SVText(phrases.driver(candidate))
                        SVButton("Hire for \(Phrases.money(candidate.hireFee))") { hire(candidate) }
                    }
                }
            } header: {
                SVHeader("Drivers looking for work")
            } footer: {
                SVText("Better drivers cost more to hire but deliver faster. You still earn the most by driving yourself.")
            }
            Section {
                ForEach(WorldMap.standard.towns.filter { $0.id != CareerState.homeTown }, id: \.id) { town in
                    if career.state.hasDepot(in: town.id) {
                        SVText("\(town.name): your depot.")
                    } else {
                        SVButton("Buy a Depot in \(town.name): \(Phrases.money(CareerState.depotPrice))") {
                            switch career.buyDepot(in: town.id) {
                            case .bought: message = "You own a depot in \(town.name) now. \(Phrases.money(career.money)) left in the bank."
                            case let .notEnoughMoney(short): message = "Not enough money. You need \(Phrases.money(short)) more. The bank can lend you some."
                            case .alreadyOwned: break
                            }
                        }
                    }
                }
            } header: {
                SVHeader("Depots")
            } footer: {
                SVText("At your depots, fuel at the yard costs half, and jobs leaving that town pay 10 percent more.")
            }
            Section {
                if career.state.loanOwed > 0 {
                    SVText("You owe the bank \(Phrases.money(career.state.loanOwed)). 15 percent of each delivery's pay goes to the bank until it's paid.")
                    SVButton("Pay Off the Loan" + (career.money < career.state.loanOwed ? ": Pay What You Can" : "")) {
                        let paid = career.repayLoan()
                        message = career.state.loanOwed == 0
                            ? "Loan paid off! Paid \(Phrases.money(paid))."
                            : "Paid \(Phrases.money(paid)). You still owe \(Phrases.money(career.state.loanOwed))."
                    }
                } else {
                    ForEach(career.state.loanOptions, id: \.self) { amount in
                        SVButton("Borrow \(Phrases.money(amount))", hint: "You pay back \(Phrases.money(Int(Double(amount) * 1.1))), 15 percent of each delivery's pay.") {
                            if career.takeLoan(amount) {
                                message = "The bank lent you \(Phrases.money(amount)). You owe \(Phrases.money(career.state.loanOwed)), paid back from your deliveries."
                            }
                        }
                    }
                }
            } header: {
                SVHeader("Bank")
            } footer: {
                SVText("Loans cost 10 percent interest. Bigger loans open up as your reputation grows.")
            }
        }
        .navigationTitle("Company")
        .svScreen("Company")
        .onAppear { career.refreshDrivers() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .confirmationDialog("Let \(confirmFire?.name ?? "this driver") go? The hiring fee isn't refunded.",
                            isPresented: Binding(get: { confirmFire != nil }, set: { if !$0 { confirmFire = nil } }),
                            titleVisibility: .visible) {
            Button("Let Them Go", role: .destructive) {
                if let d = confirmFire { career.fire(d) }
                confirmFire = nil
            }
        }
    }

    private func sendTow(_ driver: Driver) {
        message = career.sendTow(driver)
            ? "The tow is on its way. \(driver.name) is back on the road. \(Phrases.money(career.money)) left in the bank."
            : "Not enough money for a tow. You need \(Phrases.money(Driver.towCost))."
    }

    private func giveRaise(_ driver: Driver) {
        switch career.giveRaise(driver) {
        case let .promoted(stars):
            message = "\(driver.name) is now a \(stars)-star driver! Faster deliveries, more money for the company."
        case let .notEnoughMoney(short):
            message = "You need \(Phrases.money(short)) more for that raise."
        case .noRequest:
            break
        }
    }

    private func hire(_ candidate: Driver) {
        switch career.hire(candidate) {
        case .hired:
            if let hired = career.state.drivers.last, let truckID = hired.truckID {
                message = "You hired \(candidate.name). They're out on the road in the \(TruckSpec.withID(truckID).name)."
            } else {
                message = "You hired \(candidate.name). They're waiting for a truck: every truck you own is already in use, by you or your drivers. Buy another truck in the Garage, and give it to them here."
            }
        case let .notEnoughMoney(short):
            message = "Not enough money. You need \(Phrases.money(short)) more."
        case .notACandidate:
            break
        }
    }
}

extension PlayerVehicle {
    /// A picture for the Garage's headers (VoiceOver skips it and reads the name).
    var icon: String {
        switch self {
        case .truck: return "🚛"
        case .pickup: return "🛻"
        case .car: return "🚗"
        case .sportsCar: return "🏎️"
        case .motorcycle: return "🏍️"
        case .fourWheeler: return "🏁"
        }
    }
}

/// One company driver: their truck, raise, breakdowns, name, and letting them go.
struct DriverView: View {
    @EnvironmentObject private var career: CareerStore
    let driverID: UUID
    @State private var message: String?
    @State private var confirmFire: Driver?

    /// What they're doing now, for the list of drivers.
    static func status(_ driver: Driver) -> String {
        if let town = driver.brokeDownIn { return "Broken down near \(town)." }
        if driver.raiseRequest != nil { return "Asking for a raise." }
        guard let truckID = driver.truckID else { return "Waiting for a truck." }
        return "Driving the \(TruckSpec.withID(truckID).name)."
    }

    var body: some View {
        let phrases = Phrases(units: .metric)
        List {
            if let driver = career.state.drivers.first(where: { $0.id == driverID }) {
                Section {
                    SVText(phrases.driver(driver))
                    if let truckID = driver.truckID {
                        SVText("Driving the \(TruckSpec.withID(truckID).name). \(driver.jobsDone) jobs delivered, \(Phrases.money(driver.earned)) earned.")
                    } else {
                        SVText("Waiting for a truck. \(driver.jobsDone) jobs delivered, \(Phrases.money(driver.earned)) earned.")
                    }
                }
                Section {
                    NameField(label: "Rename \(driver.name)", current: driver.name) { career.renameDriver(driver, to: $0) }
                    if let town = driver.brokeDownIn {
                        if driver.stuckUntil != nil {
                            SVText("\(driver.name) is broken down near \(town), waiting for a repair.")
                        } else {
                            SVText("\(driver.name) called on the radio: their truck broke down near \(town).")
                            SVButton("Send a Tow: \(Phrases.money(Driver.towCost))", hint: "\(driver.name) is back on the road right away.") { sendTow(driver) }
                            SVButton("Let Them Wait", hint: "Free, but \(driver.name) can't work for two hours.") { career.letWait(driver) }
                        }
                    }
                    if let raise = driver.raiseRequest {
                        SVText("\(driver.name) has the experience to become a \(driver.skill + 1)-star driver and asks for a raise of \(Phrases.money(raise)). Answer within \(driver.deliveriesUntilQuit ?? Driver.patience) more deliveries, or they may quit.")
                        SVButton("Give \(driver.name) the Raise: \(Phrases.money(raise))", hint: "They become a \(driver.skill + 1)-star driver: faster, and they earn more for the company.") { giveRaise(driver) }
                        SVButton("Not Now", hint: "They keep working as they are and ask again after \(Driver.patience) more deliveries.") { career.declineRaise(driver) }
                    } else if let needed = Driver.deliveriesForRaise(skill: driver.skill) {
                        SVText("\(max(0, needed - driver.jobsDone)) more deliveries until \(driver.name) can move up a star.")
                    }
                    ForEach(career.state.freeTrucks, id: \.id) { truck in
                        SVButton("Give \(driver.name) the \(truck.name)") { career.assign(driver, to: truck) }
                    }
                    if driver.truckID != nil {
                        SVButton("Park \(driver.name)'s truck", hint: "They stop working until you give them a truck again.") { career.assign(driver, to: nil) }
                    }
                }
                Section {
                    SVButton("Let \(driver.name) go", role: .destructive) { confirmFire = driver }
                }
            } else {
                SVText("This driver no longer works for your company.")
            }
        }
        .navigationTitle("Driver")
        .svScreen("Driver")
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .confirmationDialog("Let \(confirmFire?.name ?? "this driver") go? The hiring fee isn't refunded.",
                            isPresented: Binding(get: { confirmFire != nil }, set: { if !$0 { confirmFire = nil } }),
                            titleVisibility: .visible) {
            Button("Let Them Go", role: .destructive) {
                if let d = confirmFire { career.fire(d) }
                confirmFire = nil
            }
        }
    }

    private func sendTow(_ driver: Driver) {
        message = career.sendTow(driver)
            ? "The tow is on its way. \(driver.name) is back on the road. \(Phrases.money(career.money)) left in the bank."
            : "Not enough money for a tow. You need \(Phrases.money(Driver.towCost))."
    }

    private func giveRaise(_ driver: Driver) {
        switch career.giveRaise(driver) {
        case let .promoted(stars):
            message = "\(driver.name) is now a \(stars)-star driver! Faster deliveries, more money for the company."
        case let .notEnoughMoney(short):
            message = "You need \(Phrases.money(short)) more for that raise."
        case .noRequest:
            break
        }
    }
}
