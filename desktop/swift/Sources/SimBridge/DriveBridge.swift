import Foundation
import SimCore

/// One drive on Windows: the iPhone's DrivingController without the touch screen. The Windows app sends the
/// keyboard and controller input each frame and does what the feedback asks (speech, sounds).
final class DriveBridge {
    let settings: AppSettings
    let career: CareerStore
    let drive: DriveMode
    private(set) var session: DrivingSession
    let feedback: FeedbackCoordinator
    private var tutorial: GuidedLesson?
    private let dispatch = FreeDriveDispatch()
    private var recentActions: [DrivingAction] = []
    private var resumed = false
    private var tutorialFinishedAt: Double?
    private var clock = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 60
    private(set) var cruise = CruiseControl()
    private(set) var isPaused = false
    private(set) var inStore = false
    private(set) var finished: TripSummary?
    private(set) var payout: Payout?
    private(set) var tripStatus = ""
    private var origin: String { career.state.currentTown }

    init(settings: AppSettings, career: CareerStore, drive: DriveMode) {
        self.settings = settings
        self.career = career
        self.drive = drive
        let resume = drive.isDuel ? nil : career.takePendingResume()
        let s = DriveBridge.makeSession(drive, settings, drive.isDuel ? career.truck : career.truck.worn(career.condition),
                                        fuel: career.fuelLiters, town: resume?.origin ?? career.state.currentTown)
        if let resume { s.restore(resume.snapshot) }
        s.chainsOn = career.state.hasChains
        if !drive.isDuel { s.condition = career.condition }
        session = s
        resumed = resume != nil
        feedback = FeedbackCoordinator(settings: settings)
        tutorial = makeTutorial()
    }

    private func makeTutorial() -> GuidedLesson? {
        switch drive {
        case .tutorial: return Tutorial(mode: .joystick, units: settings.units, voiceOver: false, keyboard: true)
        case .advancedTutorial: return AdvancedTutorial(units: settings.units, keyboard: true)
        default: return nil
        }
    }

    static func makeSession(_ drive: DriveMode, _ settings: AppSettings, _ truck: TruckSpec, fuel: Double, town: String) -> DrivingSession {
        let navigator: Navigator?
        switch drive {
        case .practice, .tutorial, .advancedTutorial, .trail: navigator = nil
        case .freeDrive: navigator = Navigator(map: .standard, origin: town, destination: nil)
        case let .job(job):
            navigator = job.destination.flatMap {
                Navigator(map: .standard, origin: job.origin ?? town, destination: $0, closed: job.closedRoad.map { [$0] } ?? [])
            }
        case let .duel(turn):
            navigator = turn.job.destination.flatMap { Navigator(map: .standard, origin: turn.job.origin ?? town, destination: $0) }
        }
        var duelSeed: UInt64?
        if case let .duel(turn) = drive { duelSeed = turn.seed }
        let session = DrivingSession(spec: truck, road: drive.trail?.road ?? (drive == .advancedTutorial ? .advancedLesson : .practiceLoop),
                                     goal: drive.goal, cargoMassKg: drive.job?.cargo.massKg ?? 0,
                                     timeLimit: drive.isDuel ? nil : drive.job?.timeLimit,
                                     startingFuel: drive.isTutorial || drive.isDuel ? nil : fuel,
                                     navigator: navigator, assist: settings.assist,
                                     seed: duelSeed ?? UInt64.random(in: 1...UInt64.max))
        session.trafficEnabled = settings.traffic && navigator != nil
        session.timeOfDay = TimeOfDay(hour: Bridge.shared.localHour)
        session.wildlifeEnabled = settings.wildlife && navigator != nil
        session.manualGearbox = settings.manualGearbox && !drive.isTutorial
        session.restEnabled = settings.tiredness && navigator != nil && !drive.isDuel
        session.landmarksEnabled = settings.placesAlongRoad
        session.turbo = settings.turbo && navigator != nil
        session.cargoKind = drive.job?.cargo.kind ?? .standard
        session.passenger = drive.job?.cargo.passenger
        session.dockingEnabled = settings.docking && drive.job != nil && drive.job?.tow == nil && drive.job?.emergency == nil && !drive.isDuel
        session.towPickupAt = drive.job?.tow?.pickupAt
        session.cbRadioEnabled = settings.radioVoices && navigator != nil
        session.blowoutsEnabled = navigator != nil
        if settings.weather && !drive.isTutorial {
            var rng = SystemRandomNumberGenerator()
            session.weather = Holiday.weather(using: &rng, date: Date())
        }
        if case let .duel(turn) = drive { session.weather = turn.weather }
        return session
    }

    var freeDriveEarnings: Int? { drive == .freeDrive ? Payout.freeDrive(session.stats).total : nil }

    // MARK: Lifecycle

    func start() {
        feedback.engineSound = session.spec.sound
        feedback.fuelEfficiency = session.spec.fuelEfficiency
        feedback.idleRPM = session.spec.idleRPM
        feedback.maxRPM = session.spec.maxRPM
        feedback.weather = session.weather
        feedback.timeOfDay = session.timeOfDay
        feedback.turbo = session.turbo
        feedback.chains = session.chainsOn
        feedback.cargo = drive.job?.cargo
        feedback.radioVoices = settings.radioVoices
        MusicPlayer.shared.weatherForDJ = session.weather
        feedback.hornFile = session.spec.kind.hornFile ?? career.state.horn.soundFile
        feedback.isTruck = session.spec.kind.isTruck
        feedback.vehicle = session.spec.kind
        feedback.passenger = drive.job?.cargo.passenger
        feedback.emergencyJob = drive.job?.emergency != nil ? drive.job : nil
        feedback.trail = drive.trail
        feedback.truckNickname = career.state.nickname(for: session.spec)
        feedback.freeDriveTown = career.state.currentTownName
        feedback.startingFuel = session.truck.fuelLiters
        feedback.start()
        if resumed {
            announceResume()
        } else if tutorial == nil {
            feedback.announceIntro(mode: .joystick, drive: drive)
        }
        MusicPlayer.shared.stop()
        if settings.radioOnStart { MusicPlayer.shared.startRadio() }
    }

    func stop() {
        if MusicPlayer.shared.mode == .radio { MusicPlayer.shared.stop() }
        feedback.stop()
    }

    private func closeOutUnfinished() {
        guard !drive.isTutorial, !drive.isDuel else { return }
        career.saveFuel(session.truck.fuelLiters)
        let costs = Payout.expenses(session.stats)
        let trip = TripResult(job: nil, summary: nil, stats: session.stats)
        if !costs.isEmpty { career.charge(Payout(lines: costs), trip: trip) }
    }

    func pause() {
        guard !isPaused, finished == nil else { return }
        tripStatus = feedback.phrasesForUI().tripStatus(goal: drive.goal, stats: session.stats, remaining: session.remaining,
                                                        timeLeft: session.timeLeft, earnedSoFar: freeDriveEarnings)
        isPaused = true
        MusicPlayer.shared.setPaused(true)
        feedback.setPaused(true)
    }

    func resume() {
        guard isPaused else { return }
        inStore = false
        isPaused = false
        accumulator = 0
        feedback.setPaused(false)
        MusicPlayer.shared.setPaused(false)
    }

    func endFreeDrive() {
        guard drive == .freeDrive, finished == nil else { return }
        let summary = TripSummary(goalName: drive.goal.name, stats: session.stats, stopError: 0)
        settle(summary)
        isPaused = false
        feedback.setPaused(false)
        feedback.finishFreeDrive(summary, payout: payout)
        announceAchievements()
        MusicPlayer.shared.setPaused(true)
        finished = summary
    }

    func saveForLater() {
        guard finished == nil, !drive.isTutorial, !drive.isDuel else { return }
        let kind: SavedDrive.Kind
        switch drive {
        case .practice: kind = .practice
        case .freeDrive: kind = .freeDrive
        case .job: kind = .job
        case .tutorial, .advancedTutorial, .duel, .trail: return
        }
        career.saveDrive(SavedDrive(kind: kind, job: drive.job, origin: origin, snapshot: session.snapshot))
        stop()
    }

    private func announceResume() {
        let phrases = feedback.phrasesForUI()
        var text = "Welcome back! Continuing your \(drive.job.map { "delivery of \($0.cargo.name.lowercased())" } ?? drive.goal.name)."
        if let r = session.remaining { text += " " + phrases.tripProgress(remaining: max(0, r)) }
        if let t = session.timeLeft { text += t > 0 ? " \(phrases.duration(t, roundToMinutes: t >= 120)) left." : " You're late." }
        if let forecast = session.weather.announcement, session.weather != .clear { text += " " + forecast.components(separatedBy: ". ").first! + "." }
        text += " Engine off. Press N to start the engine."
        feedback.speech.speak(text, priority: .high)
    }

    func quit() {
        if drive.isDuel, finished == nil {
            DuelResults.shared.last = .init(time: session.stats.drivingTime, crashes: session.stats.crashes, delivered: false)
        }
        if finished == nil {
            if drive == .freeDrive && session.stats.distance > 0 {
                settle(TripSummary(goalName: drive.goal.name, stats: session.stats, stopError: 0))
            } else {
                closeOutUnfinished()
            }
        }
        stop()
    }

    private func settle(_ summary: TripSummary) {
        let result: Payout?
        if drive.isTutorial { payout = nil; return }
        if drive.isDuel {
            DuelResults.shared.last = .init(time: summary.stats.drivingTime, crashes: summary.stats.crashes, delivered: true,
                                            topSpeed: summary.stats.topSpeed)
            payout = nil
            return
        }
        career.saveFuel(session.truck.fuelLiters)
        switch drive {
        case .tutorial, .advancedTutorial, .duel: result = nil
        case .practice: result = Payout.practice(summary.stats)
        case .freeDrive:
            result = Payout.freeDrive(summary.stats)
            if let town = session.navigator?.lastTown { career.move(to: town) }
        case let .job(job): result = career.state.deliveryPayout(job, summary: summary, weather: session.weather)
        case let .trail(trail): result = trail.payout(summary.stats)
        }
        let trip = TripResult(job: drive.job, summary: drive.job == nil && drive.trail == nil ? nil : summary, stats: summary.stats,
                              vehicle: session.spec.kind, trail: drive.trail)
        if var result {
            result.news = career.record(result, distance: summary.stats.distance, completing: drive.job, trip: trip,
                                        weather: session.weather)
            if let trail = drive.trail { result.news.insert(career.recordTrail(trail, time: summary.stats.drivingTime), at: 0) }
            payout = result
        } else {
            payout = nil
        }
    }

    private func announceAchievements() {
        for achievement in career.takeUnlocked() {
            feedback.speech.speak(achievement.announcement, priority: .normal)
        }
    }

    func restart() {
        if finished == nil { closeOutUnfinished() }
        session = DriveBridge.makeSession(drive, settings, career.truck.worn(career.condition), fuel: career.fuelLiters,
                                          town: career.state.currentTown)
        session.chainsOn = career.state.hasChains
        session.condition = career.condition
        payout = nil
        cruise.target = nil
        feedback.weather = session.weather
        tutorial = makeTutorial()
        tutorialFinishedAt = nil
        recentActions = []
        feedback.reset()
        announceAchievements()
        if finished != nil {
            finished = nil
            MusicPlayer.shared.setPaused(false)
            accumulator = 0
            if tutorial == nil { feedback.announceIntro(mode: .joystick, drive: drive) }
        } else {
            resume()
        }
    }

    // MARK: Input

    func perform(_ action: DrivingAction) {
        if action == .pause {
            guard finished == nil else { return }
            isPaused ? resume() : pause()
            return
        }
        guard !isPaused, finished == nil else { return }
        if tutorial != nil { recentActions.append(action) }
        if action == .horn, drive == .freeDrive, let event = dispatch.accept() { sayDispatch(event) }
        switch action {
        case .toggleRadio:
            if MusicPlayer.shared.mode == .radio {
                MusicPlayer.shared.stop()
                feedback.speech.speak("Radio off.", priority: .high)
            } else {
                MusicPlayer.shared.startRadio()
            }
            return
        case .nextSong: MusicPlayer.shared.nextSong(); return
        case .previousSong: MusicPlayer.shared.previousSong(); return
        case .toggleCruise: toggleCruise(); return
        default: break
        }
        feedback.handle(session.perform(action))
    }

    /// One frame: `dt` seconds since the last, with the pedals and steering from the keyboard or controller.
    func tick(dt rawDt: Double, input raw: DrivingInput) {
        guard !isPaused, finished == nil else { return }
        let dt = min(max(rawDt, 0), 0.1)
        clock += dt
        let cruised = cruise.apply(to: raw, speed: session.truck.speed)
        let input = cruised.input
        if cruised.cancelled { feedback.speech.speak("Cruise off.", priority: .high) }
        accumulator += dt
        var events: [SimEvent] = []
        while accumulator >= fixedStep {
            events += session.step(dt: fixedStep, input: input)
            accumulator -= fixedStep
        }
        feedback.handle(events)
        if events.contains(where: { if case .crashed = $0 { return true }; return $0 == .engineStopped }) { cruise.target = nil }
        feedback.update(session: session)
        updateTutorial(dt: dt)
        updateDispatch(dt: dt)
        updateRace(dt: dt)
        if let summary = session.summary {
            settle(summary)
            if let payout { feedback.announcePayout(payout) }
            announceAchievements()
            MusicPlayer.shared.setPaused(true)
            finished = summary
        }
    }

    // MARK: Race against Robo Rick

    private var raceAnnouncer: RaceAnnouncer?

    private func updateRace(dt: Double) {
        guard case let .duel(turn) = drive, let name = turn.raceRival else { return }
        if raceAnnouncer == nil { raceAnnouncer = RaceAnnouncer(rivalName: name, units: settings.units) }
        guard let rival = Menus.shared.tickRace(dt: dt, started: session.stats.drivingTime > 0) else { return }
        session.rival = rival
        guard session.summary == nil else { return }
        for line in raceAnnouncer!.update(myRemaining: max(0, session.remaining ?? 0), rival: rival, time: session.stats.drivingTime) {
            feedback.speech.speak(line, priority: .normal)
        }
    }

    // MARK: Truck stop store

    var storeIsOpen: Bool { !isPaused && finished == nil && session.canShop }

    func openStore() {
        guard storeIsOpen else { return }
        pause()
        inStore = true
        feedback.speech.speak("You walk into the truck stop store.", priority: .high)
    }

    func buy(_ item: StoreItem) {
        feedback.speech.speak(session.buy(item), priority: .high)
    }

    // MARK: Free Drive dispatch

    private func updateDispatch(dt: Double) {
        guard drive == .freeDrive, settings.freeDriveDispatch, finished == nil, !isPaused,
              let nav = session.navigator else { return }
        let end = nav.map.to(nav.edge)
        let townAhead = nav.map.node(end)?.isTown == true ? end : nil
        let moving = session.truck.engine == .running && session.truck.speed > 3
        guard let event = dispatch.update(dt: dt, moving: moving, townAhead: townAhead,
                                          townName: townAhead.flatMap { nav.map.node($0)?.name },
                                          metresLeft: max(0, session.road.totalLength - session.truck.position),
                                          lastTown: nav.lastTown) else { return }
        if case let .delivered(offer) = event { session.addDispatchDelivery(pay: offer.pay) }
        sayDispatch(event)
    }

    private func sayDispatch(_ event: FreeDriveDispatch.Event) {
        feedback.speech.speak(FreeDriveDispatch.text(for: event), priority: .high)
    }

    // MARK: Cruise control (C, and the Faster and Slower keys)

    private var cruiseStep: Double { settings.units == .metric ? 10 / 3.6 : 10 * 0.447_04 }

    func faster() {
        guard !isPaused, finished == nil else { return }
        if session.truck.engine != .running {
            feedback.speech.speak("Start the engine first.", priority: .high)
            return
        }
        let current = max(cruise.target ?? 0, (session.truck.speed / cruiseStep).rounded() * cruiseStep)
        cruise.target = min(session.spec.speedLimiter, current + cruiseStep)
        announceCruise()
    }

    func slower() {
        guard !isPaused, finished == nil else { return }
        let current = cruise.target ?? session.truck.speed
        cruise.target = max(0, current - cruiseStep)
        announceCruise()
    }

    private func toggleCruise() {
        if session.truck.engine != .running && !cruise.isOn {
            feedback.speech.speak("Start the engine first.", priority: .high)
            return
        }
        switch cruise.toggle(speed: session.truck.speed) {
        case .set: announceCruise()
        case .off: feedback.speech.speak("Cruise off.", priority: .high)
        case .tooSlow: feedback.speech.speak("Get moving first, then press C to hold your speed.", priority: .high)
        }
    }

    private func announceCruise() {
        guard let target = cruise.target else { return }
        let speed = settings.units.speed(target)
        feedback.speech.speak(speed == 0 ? "Stopping." : "Cruise \(speed).", priority: .high)
    }

    // MARK: Tutorial

    private func updateTutorial(dt: Double) {
        guard let tutorial else { return }
        if let line = tutorial.update(dt: dt, session: session, actions: recentActions) {
            feedback.speech.speak(line, priority: .high)
        }
        recentActions = []
        guard tutorial.isComplete else { return }
        if tutorialFinishedAt == nil {
            tutorialFinishedAt = clock
            if drive == .tutorial {
                settings.tutorialDone = true
                Out.shared.command("tutorialDone")
                career.unlock(.tutorial)
                announceAchievements()
            }
        }
        if let at = tutorialFinishedAt, clock - at > 9 {
            MusicPlayer.shared.setPaused(true)
            finished = TripSummary(goalName: "Tutorial", stats: session.stats, stopError: 0)
        }
    }
}
