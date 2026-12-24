import AVFoundation
import QuartzCore
import SimCore
import SwiftUI
import UIKit

/// Runs one driving session: the game loop, input from every source, and feedback.
final class DrivingController: NSObject, ObservableObject {
    @Published private(set) var isPaused = false
    /// Inside the truck stop store (the drive is paused meanwhile) (1.5).
    @Published private(set) var inStore = false
    /// Set when the trip is finished; the results screen shows it.
    @Published private(set) var finished: TripSummary?
    /// Trip status for the pause menu, refreshed when pausing.
    @Published private(set) var tripStatus = ""
    /// What the finished drive earned (nil for practice).
    @Published private(set) var payout: Payout?
    /// The last thing the game said, for on-screen captions ("" when there's nothing to show).
    @Published private(set) var caption = ""
    private var captionToken = 0

    /// Cruise control: set with a one-finger tap (joystick), the C key, or the Faster and Slower buttons.
    private(set) var cruise = CruiseControl()
    var cruiseTarget: Double? { cruise.target }
    // On-screen buttons (Voice Control, Switch Control): short steering taps.
    private var steerPulse: (direction: Double, until: CFTimeInterval)?

    let settings: AppSettings
    let career: CareerStore
    let drive: DriveMode
    var goal: TripGoal { drive.goal }
    private(set) var session: DrivingSession
    let touch: TouchInterpreter
    private let tilt = TiltSteering()
    private let hardware = HardwareInput()
    private let feedback: FeedbackCoordinator
    /// The guided first drive's teacher (nil for other drives).
    private var tutorial: GuidedLesson?
    /// Free Drive: the dispatcher's quick delivery offers (1.5).
    private let dispatch = FreeDriveDispatch()
    /// Gestures since the last frame, for the tutorial.
    private var recentActions: [DrivingAction] = []
    /// This drive was continued from a save.
    private var resumed = false
    /// The town this drive started from (Free Drive saves it).
    private var origin: String { career.state.currentTown }

    /// When the tutorial finished, to show the results after its last words.
    private var tutorialFinishedAt: CFTimeInterval?

    private var displayLink: CADisplayLink?
    /// Phone calls, Siri, alarms and leaving the app pause the drive (1.5).
    private var lifeObservers: [NSObjectProtocol] = []
    /// The drive was paused by a call or by leaving the game, not by the player: say so when they're back.
    private var pausedByInterruption = false
    private var lastTime: CFTimeInterval = 0
    private var accumulator: Double = 0
    private let fixedStep = 1.0 / 60

    weak var view: DrivingTouchView?

    init(settings: AppSettings, career: CareerStore, drive: DriveMode) {
        self.settings = settings
        self.career = career
        self.drive = drive
        // A duel never continues a saved drive, and everyone gets the same truck in new condition.
        let resume = drive.isDuel ? nil : career.takePendingResume()
        let newSession = DrivingController.makeSession(drive, settings, drive.isDuel ? career.truck : career.truck.worn(career.condition),
                                                       fuel: career.fuelLiters, town: resume?.origin ?? career.state.currentTown)
        if let resume { newSession.restore(resume.snapshot) }
        newSession.chainsOn = career.state.hasChains
        if !drive.isDuel { newSession.condition = career.condition }
        session = newSession
        resumed = resume != nil
        touch = TouchInterpreter(mode: settings.steeringMode, areaWidth: 800)
        feedback = FeedbackCoordinator(settings: settings)
        super.init()
        tutorial = makeTutorial()
        feedback.speech.onCaption = { [weak self] text in
            DispatchQueue.main.async { self?.showCaption(text) }
        }
        MusicPlayer.shared.onDJ = { [weak self] line in
            DispatchQueue.main.async { self?.showCaption(line.caption) }
        }
        hardware.onAction = { [weak self] action in self?.perform(action) }
        hardware.manualGearbox = { [weak self] in self?.session.manualGearbox ?? false }
        hardware.onFaster = { [weak self] in
            guard let self, !self.isPaused, self.finished == nil else { return }
            self.buttonFaster()
        }
        hardware.onSlower = { [weak self] in
            guard let self, !self.isPaused, self.finished == nil else { return }
            self.buttonSlower()
        }
        hardware.onKeyHelp = { [weak self] in self?.feedback.speech.speak(HardwareInput.keyHelp, priority: .high) }
    }

    private func makeTutorial() -> GuidedLesson? {
        switch drive {
        case .tutorial: return Tutorial(mode: settings.steeringMode, units: settings.units,
                                        voiceOver: UIAccessibility.isVoiceOverRunning)
        case .advancedTutorial: return AdvancedTutorial(units: settings.units)
        default: return nil
        }
    }

    private static func makeSession(_ drive: DriveMode, _ settings: AppSettings, _ truck: TruckSpec,
                                    fuel: Double, town: String) -> DrivingSession {
        // Jobs and Free Drive happen on the map; Practice Drive stays on the practice loop.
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
        // Duels: the same seed for every player, so the traffic and deer are the same; a full tank, no time limit.
        var duelSeed: UInt64?
        if case let .duel(turn) = drive { duelSeed = turn.seed }
        let session = DrivingSession(spec: truck, road: drive.trail?.road ?? (drive == .advancedTutorial ? .advancedLesson : .practiceLoop),
                                     goal: drive.goal, cargoMassKg: drive.job?.cargo.massKg ?? 0,
                                     timeLimit: drive.isDuel ? nil : drive.job?.timeLimit,
                                     startingFuel: drive.isTutorial || drive.isDuel ? nil : fuel, // the tutorial is on the house
                                     navigator: navigator,
                                     assist: settings.assist,
                                     seed: duelSeed ?? UInt64.random(in: 1...UInt64.max))
        // Traffic on the map; the practice loop stays quiet for learning.
        session.trafficEnabled = settings.traffic && navigator != nil
        // Day and night follow the player's clock; deer on the map's country and mountain roads.
        session.timeOfDay = ScreenshotMode.isOn ? .day : TimeOfDay(hour: Calendar.current.component(.hour, from: Date()))
        session.wildlifeEnabled = settings.wildlife && navigator != nil && !ScreenshotMode.isOn
        // Manual gearbox everywhere except the tutorial, which teaches the basics.
        session.manualGearbox = settings.manualGearbox && !drive.isTutorial
        // Tiredness on real drives only: not the tutorial, the practice loop, duels or races.
        session.restEnabled = settings.tiredness && navigator != nil && !drive.isDuel && !ScreenshotMode.isOn
        session.landmarksEnabled = settings.placesAlongRoad
        // Turbo Mode on jobs and Free Drive only: never the tutorial or the practice loop.
        session.turbo = settings.turbo && navigator != nil && !ScreenshotMode.isOn
        session.cargoKind = drive.job?.cargo.kind ?? .standard
        session.passenger = drive.job?.cargo.passenger
        session.dockingEnabled = settings.docking && drive.job != nil && drive.job?.tow == nil && drive.job?.emergency == nil && !drive.isDuel && !ScreenshotMode.isOn
        session.towPickupAt = drive.job?.tow?.pickupAt
        session.cbRadioEnabled = settings.radioVoices && navigator != nil && !ScreenshotMode.isOn
        session.blowoutsEnabled = navigator != nil && !ScreenshotMode.isOn
        // Weather for every drive except the tutorial (and screenshots).
        if settings.weather && !drive.isTutorial && !ScreenshotMode.isOn {
            var rng = SystemRandomNumberGenerator()
            // Snow some days in winter, by the player's own calendar.
            session.weather = Holiday.weather(using: &rng, date: Date())
        }
        if case let .duel(turn) = drive { session.weather = turn.weather }
        return session
    }

    /// Leaving or restarting a drive that didn't finish: keep the fuel level and charge any fuel or tow costs.
    private func closeOutUnfinished() {
        guard !drive.isTutorial, !drive.isDuel else { return }
        career.saveFuel(session.truck.fuelLiters)
        let costs = Payout.expenses(session.stats)
        let trip = TripResult(job: nil, summary: nil, stats: session.stats)
        if !costs.isEmpty { career.charge(Payout(lines: costs), trip: trip) }
        // Anything earned is announced by the next drive, or by the menu after quitting.
    }

    /// Free Drive's pay so far (nil for other drives).
    var freeDriveEarnings: Int? {
        drive == .freeDrive ? Payout.freeDrive(session.stats).total : nil
    }

    // MARK: Lifecycle

    func start() {
        guard displayLink == nil else { return }
        tilt.rangeDegrees = settings.tiltRange
        tilt.invert = settings.invertTilt
        if settings.steeringMode == .tilt { tilt.start() }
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
        hardware.start()
        watchInterruptions()

        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTime = 0
        UIApplication.shared.isIdleTimerDisabled = true
        // The tutorial speaks its own welcome; a continued drive gets a welcome back.
        if resumed {
            announceResume()
        } else if tutorial == nil {
            feedback.announceIntro(mode: settings.steeringMode, drive: drive)
        }
        MusicPlayer.shared.stop()
        if settings.radioOnStart && !ScreenshotMode.isOn { MusicPlayer.shared.startRadio() }
    }

    func stop() {
        // Runs twice when leaving (quit button, then the screen closing), sometimes after the menu
        // music has already started again: only ever turn off the radio, never the menu music.
        guard displayLink != nil else { return }
        if MusicPlayer.shared.mode == .radio { MusicPlayer.shared.stop() }
        displayLink?.invalidate()
        displayLink = nil
        feedback.stop()
        tilt.stop()
        hardware.stop()
        lifeObservers.forEach(NotificationCenter.default.removeObserver)
        lifeObservers = []
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// A phone call, Siri or an alarm (audio interruption), or leaving the game (the app switcher, Control Center,
    /// a notification you open), pauses the drive so you don't crash while you're away. You resume it yourself.
    private func watchInterruptions() {
        guard lifeObservers.isEmpty, !ScreenshotMode.isOn else { return }
        let nc = NotificationCenter.default
        func interrupted() {
            guard !isPaused, finished == nil else { return }
            pause()
            pausedByInterruption = true
        }
        lifeObservers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue { interrupted() }
        })
        lifeObservers.append(nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            interrupted()
        })
        lifeObservers.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.pausedByInterruption, self.isPaused else { return }
            self.pausedByInterruption = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let how = UIAccessibility.isVoiceOverRunning || SelfVoice.shared.isActive
                    ? "Two-finger double tap to resume." : "Press Resume Driving when you're ready."
                self.feedback.speech.speak("The drive paused while you were away. " + how, priority: .high)
            }
        })
    }

    func pause() {
        guard !isPaused, finished == nil else { return }
        tripStatus = feedback.phrasesForUI().tripStatus(goal: goal, stats: session.stats, remaining: session.remaining,
                                                        timeLeft: session.timeLeft, earnedSoFar: freeDriveEarnings)
        isPaused = true
        MusicPlayer.shared.setPaused(true)
        touch.reset()
        feedback.setPaused(true)
    }

    func resume() {
        guard isPaused else { return }
        inStore = false
        pausedByInterruption = false
        isPaused = false
        lastTime = 0
        accumulator = 0
        tilt.recenter()
        feedback.setPaused(false)
        MusicPlayer.shared.setPaused(false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let view = self?.view else { return }
            UIAccessibility.post(notification: .screenChanged, argument: view)
        }
    }

    /// Ends a Free Drive and pays for the distance driven.
    func endFreeDrive() {
        guard drive == .freeDrive, finished == nil else { return }
        let summary = TripSummary(goalName: goal.name, stats: session.stats, stopError: 0)
        settle(summary)
        isPaused = false
        feedback.setPaused(false)
        feedback.finishFreeDrive(summary, payout: payout)
        announceAchievements()
        MusicPlayer.shared.setPaused(true)
        finished = summary
    }

    /// Saves the drive where it is, to pick up later from the main menu. Nothing is paid or charged yet: that
    /// happens when the drive is finished.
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
        var text = "Welcome back! Continuing your \(drive.job.map { "delivery of \($0.cargo.name.lowercased())" } ?? goal.name)."
        if let r = session.remaining { text += " " + phrases.tripProgress(remaining: max(0, r)) }
        if let t = session.timeLeft { text += t > 0 ? " \(phrases.duration(t, roundToMinutes: t >= 120)) left." : " You're late." }
        if let forecast = session.weather.announcement, session.weather != .clear { text += " " + forecast.components(separatedBy: ". ").first! + "." }
        text += " Engine off. Three-finger double tap starts the engine."
        feedback.speech.speak(text, priority: .high)
    }

    // MARK: Online Race

    private var raceAnnouncer: RaceAnnouncer?
    private var raceSendTimer = 0.0

    private var raceRival: String? {
        if case let .duel(turn) = drive { return turn.raceRival }
        return nil
    }

    private var myRaceState: RivalState {
        RivalState(remaining: max(0, session.remaining ?? 0), lateral: session.truck.lateralOffset,
                   speed: session.truck.speed, crashes: session.stats.crashes,
                   drivingTime: session.stats.drivingTime, finished: session.summary != nil)
    }

    /// Each frame of an Online Race: the other truck onto the road, our state out, and news about them.
    private func updateRace(dt: Double) {
        guard let name = raceRival, let link = RaceLink.current else { return }
        if raceAnnouncer == nil { raceAnnouncer = RaceAnnouncer(rivalName: name, units: settings.units) }
        link.tickBot(dt: dt, started: session.stats.drivingTime > 0)
        session.rival = link.rival
        raceSendTimer += dt
        if raceSendTimer >= 0.25 || session.summary != nil {
            raceSendTimer = 0
            link.send(myRaceState)
        }
        guard session.summary == nil, let rival = link.rival else { return }
        for line in raceAnnouncer!.update(myRemaining: myRaceState.remaining, rival: rival, time: session.stats.drivingTime) {
            feedback.speech.speak(line, priority: .normal)
        }
    }

    /// Leaving mid-drive: Free Drive still pays for the distance; an unfinished job pays nothing.
    func quit() {
        if raceRival != nil, finished == nil { RaceLink.current?.sendQuit() }
        // Giving up a duel turn: it counts, as not finished.
        if drive.isDuel, finished == nil {
            DuelResults.shared.last = .init(time: session.stats.drivingTime, crashes: session.stats.crashes, delivered: false)
        }
        if finished == nil {
            if drive == .freeDrive && session.stats.distance > 0 {
                settle(TripSummary(goalName: goal.name, stats: session.stats, stopError: 0))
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
        case .tutorial, .advancedTutorial: result = nil
        case .practice: result = Payout.practice(summary.stats)
        case .freeDrive:
            result = Payout.freeDrive(summary.stats)
            if let town = session.navigator?.lastTown { career.move(to: town) }
        case let .job(job): result = career.state.deliveryPayout(job, summary: summary, weather: session.weather)
        case .duel: result = nil
        case let .trail(trail): result = trail.payout(summary.stats)
        }
        let trip = TripResult(job: drive.job, summary: drive.job == nil && drive.trail == nil ? nil : summary, stats: summary.stats,
                              vehicle: session.spec.kind, trail: drive.trail)
        if var result {
            // Reputation and contract news are read out after the pay.
            result.news = career.record(result, distance: summary.stats.distance, completing: drive.job, trip: trip,
                                        weather: session.weather)
            if let trail = drive.trail { result.news.insert(career.recordTrail(trail, time: summary.stats.drivingTime), at: 0) }
            payout = result
        } else {
            payout = nil
        }
        // A great delivery (no crashes, a good stop) from a player who knows the game: a good moment to ask for a
        // rating, once per version, when they're back at the main menu.
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        if drive.job != nil, summary.stats.crashes == 0, summary.stopRating != .overshot,
           career.state.jobsCompleted >= 3, settings.ratingAskedVersion != version, !ScreenshotMode.isOn {
            settings.ratingAskedVersion = version
            career.askForRating = true
        }
    }

    /// Speaks achievements just earned, after whatever is being said now.
    private func announceAchievements() {
        for achievement in career.takeUnlocked() {
            feedback.speech.speak(achievement.announcement, priority: .normal)
        }
    }

    func restart() {
        if finished == nil { closeOutUnfinished() }
        session = DrivingController.makeSession(drive, settings, career.truck.worn(career.condition), fuel: career.fuelLiters,
                                                town: career.state.currentTown)
        session.chainsOn = career.state.hasChains
        session.condition = career.condition
        payout = nil
        cruise.target = nil
        steerPulse = nil
        feedback.weather = session.weather
        tutorial = makeTutorial()
        tutorialFinishedAt = nil
        recentActions = []
        feedback.reset()
        announceAchievements()
        touch.reset()
        tilt.recenter()
        if finished != nil {
            finished = nil
            MusicPlayer.shared.setPaused(false)
            lastTime = 0
            accumulator = 0
            if tutorial == nil { feedback.announceIntro(mode: settings.steeringMode, drive: drive) }
            focusDrivingView()
        } else {
            resume()
        }
    }

    private func focusDrivingView() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let view = self?.view else { return }
            UIAccessibility.post(notification: .screenChanged, argument: view)
        }
    }

    // MARK: Input

    func touchesChanged(_ phase: UITouch.Phase, _ touches: Set<UITouch>, in view: UIView) {
        guard !isPaused, finished == nil else { return }
        let now = CACurrentMediaTime()
        touch.areaWidth = Double(view.bounds.width)
        for t in touches {
            let id = ObjectIdentifier(t).hashValue
            let p = t.location(in: view)
            let point = TouchPoint(x: Double(p.x), y: Double(p.y))
            switch phase {
            case .began: touch.began(id: id, at: point, time: now)
            case .moved: touch.moved(id: id, to: point, time: now)
            default: touch.ended(id: id, at: point, time: now)
            }
        }
    }

    func perform(_ action: DrivingAction) {
        if action == .pause {
            guard finished == nil else { return }
            isPaused ? resume() : pause()
            return
        }
        guard !isPaused, finished == nil else { return }
        if tutorial != nil { recentActions.append(action) }
        // Free Drive: a honk takes the dispatcher's offer (and still honks).
        if action == .horn, drive == .freeDrive, let event = dispatch.accept() { sayDispatch(event) }
        // Starting the engine: you're holding the phone the way you drive now, so that's straight.
        if action == .toggleEngine && session.truck.engine == .off { tilt.recenter() }
        switch action {
        case .toggleRadio, .nextSong, .previousSong:
            handleRadio(action)
            return
        case .toggleCruise:
            toggleCruise()
            return
        default:
            break
        }
        feedback.handle(session.perform(action))
    }

    private func handleRadio(_ action: DrivingAction) {
        let music = MusicPlayer.shared
        if music.source == .otherApp {
            // Spotify and other apps play on their own; games can't change their songs.
            feedback.speech.speak("Your music app is the radio. Change songs or the volume in that app, or with your headphones.",
                                  priority: .high)
            return
        }
        guard music.hasRadio else {
            feedback.speech.speak(MusicPlayer.shared.source == .gameRadio ? "No radio in this truck yet."
                                  : "No songs chosen for the radio yet. Add some in Settings, Truck radio.", priority: .high)
            return
        }
        switch action {
        case .toggleRadio:
            if music.mode == .radio {
                music.stop()
                feedback.speech.speak("Radio off.", priority: .high)
                return
            }
            music.startRadio()
        case .nextSong:
            music.nextSong()
        case .previousSong:
            music.previousSong()
        default:
            return
        }
        feedback.speech.speak("Radio: \(music.currentSongName ?? "on").", priority: .high)
    }

    // MARK: Game loop

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = lastTime == 0 ? fixedStep : min(now - lastTime, 0.1)
        lastTime = now

        for gesture in touch.update(time: now) {
            // Manual gearbox: the three-finger swipes left and right become the gear lever.
            if settings.manualGearbox, gesture == .swipe(fingers: 3, direction: .right) { perform(.shiftUp); continue }
            if settings.manualGearbox, gesture == .swipe(fingers: 3, direction: .left) { perform(.shiftDown); continue }
            // With the phone as a steering wheel, a quick tap is a pedal blip, not cruise control.
            if gesture == .tap(fingers: 1, count: 1), settings.steeringMode == .tilt { continue }
            // Cruise control's tap can be turned off in Settings (C on a keyboard still works).
            if gesture == .tap(fingers: 1, count: 1), !settings.cruiseTap { continue }
            // Tutorial: a one-finger double tap starts the engine too, for when VoiceOver takes the three-finger one.
            if gesture == .tap(fingers: 1, count: 2), (tutorial as? Tutorial)?.waitingForEngine == true,
               session.truck.engine == .off { perform(.toggleEngine); continue }
            // At a truck stop, stopped: a one-finger double tap goes inside the store.
            if gesture == .tap(fingers: 1, count: 2) {
                if storeIsOpen { openStore() } else if session.truck.engine == .off { perform(.toggleEngine) }
                continue
            }
            if let action = GestureMap.action(for: gesture) { perform(action) }
        }
        guard !isPaused, finished == nil else { return }

        var input = touch.input(at: now)
        if settings.steeringMode == .tilt {
            let orientation = view?.window?.windowScene?.interfaceOrientation ?? .landscapeRight
            input.steer = tilt.steer(orientation: orientation)
        }
        input = input.merged(with: hardware.poll())
        // Cruise control holds the speed; a firm brake turns it off.
        let cruised = cruise.apply(to: input, speed: session.truck.speed)
        input = cruised.input
        if cruised.cancelled { feedback.speech.speak("Cruise off.", priority: .high) }
        input = input.merged(with: buttonInput(now: now))
        if ScreenshotMode.isOn {
            if session.truck.engine == .off { feedback.handle(session.perform(.toggleEngine)) }
            input = ScreenshotMode.autopilot(session)
        }

        accumulator += dt
        var events: [SimEvent] = []
        while accumulator >= fixedStep {
            events += session.step(dt: fixedStep, input: input)
            accumulator -= fixedStep
        }
        feedback.handle(events)
        if events.contains(where: { if case .crashed = $0 { return true }; return $0 == .engineStopped }) { cruise.target = nil }
        feedback.update(session: session)
        view?.setNeedsDisplay()
        updateTutorial(dt: dt, now: now)
        updateRace(dt: dt)
        updateDispatch(dt: dt)
        if let summary = session.summary {
            settle(summary)
            if let payout { feedback.announcePayout(payout) }
            announceAchievements()
            touch.reset()
            MusicPlayer.shared.setPaused(true)
            finished = summary
        }
    }

    // MARK: Truck stop store

    /// Whether a one-finger double tap would go into the store right now.
    var storeIsOpen: Bool { !isPaused && finished == nil && session.canShop }

    func openStore() {
        guard storeIsOpen else { return }
        pause()
        inStore = true
        feedback.speech.speak("You walk into the truck stop store.", priority: .high)
    }

    func buy(_ item: StoreItem) {
        let text = session.buy(item)
        feedback.speech.speak(text, priority: .high)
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
        let text = FreeDriveDispatch.text(for: event)
        feedback.speech.speak(text, priority: .high)
        showCaption(text)
    }

    // MARK: Captions

    private func showCaption(_ text: String) {
        guard settings.captions else { return }
        caption = tr(text)
        captionToken += 1
        let token = captionToken
        // Long enough to read: about a third of a second per word, at least 4 seconds.
        let seconds = max(4, Double(text.split(separator: " ").count) * 0.33)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.captionToken == token { self?.caption = "" }
        }
    }

    // MARK: On-screen buttons

    private var cruiseStep: Double { settings.units == .metric ? 10 / 3.6 : 10 * 0.447_04 }

    /// Speeds up by 10 (km/h or mph), holding that speed.
    func buttonFaster() {
        guard !isPaused, finished == nil else { return }
        if session.truck.engine != .running {
            feedback.speech.speak("Start the engine first.", priority: .high)
            return
        }
        let current = max(cruise.target ?? 0, (session.truck.speed / cruiseStep).rounded() * cruiseStep)
        cruise.target = min(session.spec.speedLimiter, current + cruiseStep)
        announceCruise()
    }

    /// Slows down by 10; at the bottom, stops.
    func buttonSlower() {
        guard !isPaused, finished == nil else { return }
        let current = cruise.target ?? session.truck.speed
        cruise.target = max(0, current - cruiseStep)
        announceCruise()
    }

    func buttonStop() {
        guard !isPaused, finished == nil else { return }
        cruise.target = 0
        feedback.speech.speak("Stopping.", priority: .high)
    }

    /// A short nudge to the side: about half a meter.
    func buttonSteer(_ direction: Double) {
        guard !isPaused, finished == nil else { return }
        steerPulse = (direction, CACurrentMediaTime() + 0.35)
    }

    /// The one-finger tap (or C): hold the speed you're going, or turn cruise off.
    private func toggleCruise() {
        if session.truck.engine != .running && !cruise.isOn {
            feedback.speech.speak("Start the engine first.", priority: .high)
            return
        }
        switch cruise.toggle(speed: session.truck.speed) {
        case .set: announceCruise()
        case .off: feedback.speech.speak("Cruise off.", priority: .high)
        case .tooSlow: feedback.speech.speak("Get moving first, then tap to hold your speed.", priority: .high)
        }
    }

    private func announceCruise() {
        guard let target = cruise.target else { return }
        let speed = settings.units.speed(target)
        feedback.speech.speak(speed == 0 ? "Stopping." : "Cruise \(speed).", priority: .high)
    }

    /// The pedals and steering the buttons ask for this frame.
    private func buttonInput(now: CFTimeInterval) -> DrivingInput {
        var input = DrivingInput()
        if let pulse = steerPulse {
            if now < pulse.until { input.steer = pulse.direction } else { steerPulse = nil }
        }
        return input
    }

    // MARK: Tutorial

    private func updateTutorial(dt: Double, now: CFTimeInterval) {
        guard let tutorial else { return }
        if let line = tutorial.update(dt: dt, session: session, actions: recentActions) {
            feedback.speech.speak(line, priority: .high)
        }
        recentActions = []
        guard tutorial.isComplete else { return }
        if tutorialFinishedAt == nil {
            tutorialFinishedAt = now
            if drive == .tutorial {
                settings.tutorialDone = true
                career.unlock(.tutorial)
                announceAchievements()
            }
        }
        // Let the closing words play before the results screen takes VoiceOver's focus.
        if let at = tutorialFinishedAt, now - at > 9 {
            touch.reset()
            MusicPlayer.shared.setPaused(true)
            finished = TripSummary(goalName: "Tutorial", stats: session.stats, stopError: 0)
        }
    }
}
