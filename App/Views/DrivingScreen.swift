import SimCore
import SwiftUI

struct DrivingScreen: View {
    @StateObject private var controller: DrivingController
    let onExit: () -> Void

    init(settings: AppSettings, career: CareerStore, drive: DriveMode, onExit: @escaping () -> Void) {
        _controller = StateObject(wrappedValue: DrivingController(settings: settings, career: career, drive: drive))
        self.onExit = onExit
    }

    private var showButtons: Bool { controller.settings.drivingButtons || UIAccessibility.isSwitchControlRunning }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                DrivingSurface(controller: controller, isPaused: controller.isPaused || controller.finished != nil)
                    .ignoresSafeArea()
                    .accessibilityHidden(controller.isPaused || controller.finished != nil)
                if showButtons && controller.finished == nil && !controller.isPaused {
                    DrivingButtons(controller: controller)
                }
            }
            if controller.storeIsOpen && !controller.inStore && !showButtons {
                VStack {
                    Button(tr("Go Inside the Store")) { controller.openStore() }
                        .font(.title2.weight(.bold))
                        .buttonStyle(.borderedProminent)
                        .accessibilityHint(tr("Or one-finger double tap on the driving area."))
                        .padding(.top, 24)
                    Spacer()
                }
            }
            if controller.settings.captions && !controller.caption.isEmpty && controller.finished == nil {
                VStack {
                    Spacer()
                    Text(controller.caption)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
                        .padding(.bottom, 18).padding(.horizontal, 40)
                        // VoiceOver and the game voice already say this out loud.
                        .accessibilityHidden(true)
                }
                .allowsHitTesting(false)
            }

            if let summary = controller.finished {
                TripCompleteView(
                    summary: summary,
                    payout: controller.payout,
                    balance: controller.career.money,
                    isFreeDrive: controller.drive == .freeDrive,
                    isTutorial: controller.drive.isTutorial,
                    isAdvancedTutorial: controller.drive == .advancedTutorial,
                    units: controller.settings.units,
                    driveAgain: controller.drive.job == nil && !controller.drive.isTutorial ? controller.restart : nil,
                    quit: {
                        controller.stop()
                        onExit()
                    }
                )
            } else if controller.inStore {
                TruckStopStoreView(buy: controller.buy, leave: controller.resume)
            } else if controller.isPaused {
                PauseMenuView(
                    status: controller.tripStatus,
                    drive: controller.drive,
                    resume: controller.resume,
                    skipDocking: controller.session.docking == nil ? nil : {
                        controller.resume()
                        controller.perform(.skipDocking)
                    },
                    goInside: controller.finished == nil && controller.session.canShop ? {
                        controller.resume()
                        controller.openStore()
                    } : nil,
                    siren: controller.session.spec.isEmergency ? controller.session.emergencyLightsOn : nil,
                    toggleSiren: {
                        controller.resume()
                        controller.perform(.toggleSiren)
                    },
                    fourWheelDrive: controller.session.spec.hasFourWheelDrive ? controller.session.fourWheelDrive : nil,
                    toggleFourWheelDrive: {
                        controller.resume()
                        controller.perform(.toggleFourWheelDrive)
                    },
                    restart: controller.restart,
                    endFreeDrive: controller.endFreeDrive,
                    saveForLater: controller.drive.isTutorial || controller.drive.isDuel ? nil : {
                        controller.saveForLater()
                        onExit()
                    },
                    quit: {
                        controller.quit()
                        onExit()
                    }
                )
            }
        }
        .onAppear {
            OrientationLock.driving()
            controller.start()
            // Self-voicing steps aside while driving: the game's own gestures and voice take over.
            SelfVoice.shared.resume = nil
            SelfVoice.shared.driving = true
        }
        .onDisappear {
            controller.stop()
            OrientationLock.menus(controller.settings.menuOrientation)
            SelfVoice.shared.resume = nil
            SelfVoice.shared.driving = false
        }
        // The pause menu and the results are menus: they face the way menus do; driving turns sideways again.
        .onChange(of: controller.isPaused || controller.finished != nil) { _, inMenu in
            if inMenu { OrientationLock.menus(controller.settings.menuOrientation) } else { OrientationLock.driving() }
            // Paused: self-voicing reads the pause menu, and a two-finger swipe up or down resumes.
            SelfVoice.shared.resume = controller.isPaused && controller.finished == nil ? { controller.resume() } : nil
            SelfVoice.shared.driving = !inMenu
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

/// Inside the truck stop (1.5): drinks, snacks and sit-down meals while the tank fills.
struct TruckStopStoreView: View {
    let buy: (StoreItem) -> Void
    let leave: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    SVHeader("Truck Stop Store")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                    SVText("Coffee and energy drinks keep you awake longer. A sit-down meal is as good as a nap. It comes off your pay.")
                        .font(.body)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    ForEach(StoreItem.menu) { item in
                        SVButton("\(item.name), \(Phrases.money(item.price))") { buy(item) }
                            .buttonStyle(.bordered)
                    }
                    SVButton("Back to the Truck", hint: "Or two-finger double tap, or two-finger swipe up.", action: leave)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .padding(24)
            }
        }
        .svScreen("Truck Stop Store")
    }
}

struct PauseMenuView: View {
    let status: String
    let drive: DriveMode
    let resume: () -> Void
    /// Finishes a delivery without docking (nil unless backing into the dock).
    let skipDocking: (() -> Void)?
    /// Stopped at a truck stop: go inside the store (nil elsewhere).
    let goInside: (() -> Void)?
    /// Emergency vehicles: whether the lights and siren are on (nil for other vehicles).
    let siren: Bool?
    let toggleSiren: () -> Void
    /// Pickup and four-wheeler: whether four-wheel drive is on (nil for vehicles without it).
    let fourWheelDrive: Bool?
    let toggleFourWheelDrive: () -> Void
    let restart: () -> Void
    let endFreeDrive: () -> Void
    /// Saves the drive to continue later (nil for the tutorial).
    let saveForLater: (() -> Void)?
    let quit: () -> Void
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    SVText("Paused")
                        .font(.largeTitle.bold())
                    SVText(status)
                        .font(.body)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focused)
                SVButton("Resume Driving", hint: "Or two-finger double tap, or two-finger swipe up.", action: resume)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                if let skipDocking {
                    SVButton("Skip Docking", hint: "Finishes the delivery without backing into the dock. No docking bonus.", action: skipDocking)
                        .buttonStyle(.bordered)
                }
                if let goInside {
                    SVButton("Go Inside the Truck Stop Store", hint: "Food and drinks.", action: goInside)
                        .buttonStyle(.bordered)
                }
                if let siren {
                    SVButton(siren ? "Turn Off Lights and Siren" : "Turn On Lights and Siren",
                             hint: siren ? "Resumes driving." : "Traffic ahead pulls over, and the police won't stop you for speeding. Resumes driving.",
                             action: toggleSiren)
                        .buttonStyle(.bordered)
                }
                if let fourWheelDrive {
                    SVButton(fourWheelDrive ? "Switch to Two-Wheel Drive" : "Switch to Four-Wheel Drive",
                             hint: fourWheelDrive ? "Better on fuel. Resumes driving." : "More grip on dirt, rain and snow, but more fuel and a lower top speed. Resumes driving.",
                             action: toggleFourWheelDrive)
                        .buttonStyle(.bordered)
                }
                if let saveForLater {
                    SVButton("Save and Continue Later", hint: "Saves this drive exactly where you are. Continue it from the main menu any time.", action: saveForLater)
                        .buttonStyle(.bordered)
                }
                switch drive {
                case .freeDrive:
                    SVButton("End Drive and Get Paid", action: endFreeDrive)
                        .buttonStyle(.bordered)
                    SVButton("Restart from the Start", hint: "Starts a new Free Drive. The distance so far is not paid.", action: restart)
                        .buttonStyle(.bordered)
                case .job:
                    SVButton("Restart This Job", action: restart)
                        .buttonStyle(.bordered)
                    SVButton("Abandon Job", role: .destructive, hint: "Returns to the main menu. Unfinished jobs don't pay.", action: quit)
                        .buttonStyle(.bordered)
                case let .duel(turn):
                    SVButton(turn.raceRival == nil ? "Give Up This Turn" : "Leave the Race", role: .destructive,
                             hint: turn.raceRival == nil ? "Ends your turn. It counts as not finished."
                                                         : "You lose the race, and the other player is told you left.",
                             action: quit)
                        .buttonStyle(.bordered)
                case .practice, .trail:
                    SVButton("Restart from the Start", action: restart)
                        .buttonStyle(.bordered)
                case .tutorial, .advancedTutorial:
                    SVButton("Start the Tutorial Over", action: restart)
                        .buttonStyle(.bordered)
                }
                if drive.job == nil {
                    SVButton("Quit to Main Menu", role: .destructive,
                             hint: drive == .freeDrive ? "You're paid for the distance driven so far." : "", action: quit)
                        .buttonStyle(.bordered)
                }
            }
            .font(.title2)
            .padding()
        }
        .accessibilityAction(.escape, resume)
        // VoiceOver's two-finger double tap resumes too.
        .accessibilityAction(.magicTap, resume)
        .svScreen("Paused")
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true }
        }
    }
}

struct TripCompleteView: View {
    let summary: TripSummary
    let payout: Payout?
    let balance: Int
    let isFreeDrive: Bool
    var isTutorial = false
    var isAdvancedTutorial = false
    let units: UnitSystem
    let driveAgain: (() -> Void)?
    let quit: () -> Void
    @AccessibilityFocusState private var focused: Bool

    private var phrases: Phrases { Phrases(units: units) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        SVText(isTutorial ? "Tutorial Complete!" : isFreeDrive ? "Drive Ended" : "Delivered!")
                            .font(.largeTitle.bold())
                        if isTutorial {
                            SVText(isAdvancedTutorial
                                 ? "You've learned what's around me, pulling into a truck stop, and the engine brake on a steep hill. Duel Mode and Online Race are on the main menu, the Road Train is in the Garage, and the manual gearbox and Tiredness and naps are in Settings."
                                 : "You've learned the engine, pedals, steering, the dashboard, GPS, signals, curves, the horn and stopping. Take a job from the Job Board to start earning money, or try a Practice Drive. The controls are always in How to Drive on the main menu.")
                                .font(.body)
                                .multilineTextAlignment(.center)
                        } else {
                        SVText(isFreeDrive ? phrases.tripResults(summary.stats)
                                         : phrases.arrived(summary).replacingOccurrences(of: "Delivered! ", with: ""))
                            .font(.body)
                            .multilineTextAlignment(.center)
                        }
                        if isTutorial {
                            EmptyView()
                        } else if let payout {
                            SVText(phrases.payout(payout))
                                .font(.title3.bold())
                                .multilineTextAlignment(.center)
                            SVText("Bank balance: \(Phrases.money(balance)).")
                                .font(.body)
                        } else {
                            SVText("Practice drives don't pay. Take a job from the Job Board to earn money.")
                                .font(.body)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .foregroundStyle(.white)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focused)
                    if let driveAgain {
                        SVButton("Drive Again", action: driveAgain)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut("r", modifiers: .command)
                    }
                    SVButton("Main Menu", action: quit)
                        .buttonStyle(.bordered)
                        .keyboardShortcut(.cancelAction)
                }
                .font(.title2)
                .padding()
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            // The spoken summary plays first; then VoiceOver lands on the results.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focused = true }
        }
        .svScreen("Results")
    }
}

/// Big buttons for every driving action: for Voice Control ("Tap Faster"), Switch Control, or anyone who prefers buttons.
struct DrivingButtons: View {
    @ObservedObject var controller: DrivingController

    private struct Item: Identifiable {
        let id: String
        let hint: String
        let action: () -> Void
    }

    private var items: [Item] {
        let c = controller
        let store = c.storeIsOpen ? [Item(id: "Truck Stop Store", hint: "Go inside the store.") { c.openStore() }] : []
        let siren = c.session.spec.isEmergency
            ? [Item(id: "Siren", hint: "Lights and siren on or off. Traffic pulls over.") { c.perform(.toggleSiren) }] : []
        return store + siren + [
            Item(id: "Engine", hint: "Start or stop the engine.") { c.perform(.toggleEngine) },
            Item(id: "Faster", hint: "Speed up by 10 and hold that speed.") { c.buttonFaster() },
            Item(id: "Slower", hint: "Slow down by 10.") { c.buttonSlower() },
            Item(id: "Stop", hint: "Brake to a stop.") { c.buttonStop() },
            Item(id: "Steer Left", hint: "A short nudge to the left.") { c.buttonSteer(-1) },
            Item(id: "Steer Right", hint: "A short nudge to the right.") { c.buttonSteer(1) },
            Item(id: "Signal Left", hint: "Turn signal left.") { c.perform(.signal(.left)) },
            Item(id: "Signal Right", hint: "Turn signal right.") { c.perform(.signal(.right)) },
            Item(id: "Cancel Signal", hint: "Turn the signal off.") { c.perform(.cancelSignal) },
            Item(id: "Dashboard", hint: "Speed, gear, fuel and more.") { c.perform(.speakDashboard) },
            Item(id: "GPS", hint: "What's on the road ahead.") { c.perform(.speakRoadAhead) },
            Item(id: "Around Me", hint: "Traffic, deer, hills and more near the truck.") { c.perform(.speakAroundMe) },
            Item(id: "Horn", hint: "Sound the horn.") { c.perform(.horn) },
            Item(id: "Pause", hint: "The pause menu.") { c.perform(.pause) },
        ]
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(items) { item in
                    Button(action: item.action) {
                        Text(item.id)
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(item.id == "Stop" ? .red : .blue)
                    .accessibilityHint(item.hint)
                }
            }
            .padding(8)
        }
        .frame(width: 280)
        .background(Color.black)
    }
}
