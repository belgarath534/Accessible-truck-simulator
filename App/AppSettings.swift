import UIKit
import Foundation
import SimCore

/// Player preferences, saved to UserDefaults.
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var steeringMode: TouchSteeringMode { didSet { defaults.set(steeringMode.rawValue, forKey: "steeringMode") } }
    @Published var invertTilt: Bool { didSet { defaults.set(invertTilt, forKey: "invertTilt") } }
    /// How far (degrees) you tilt the phone for full steering lock.
    @Published var tiltRange: Double { didSet { defaults.set(tiltRange, forKey: "tiltRange") } }
    @Published var assist: SteeringAssist { didSet { defaults.set(assist.rawValue, forKey: "assist") } }
    @Published var units: UnitSystem { didSet { defaults.set(units.rawValue, forKey: "units") } }
    @Published var laneGuidanceTone: Bool { didSet { defaults.set(laneGuidanceTone, forKey: "laneGuidanceTone") } }
    @Published var announceSpeed: Bool { didSet { defaults.set(announceSpeed, forKey: "announceSpeed") } }
    @Published var announceGears: Bool { didSet { defaults.set(announceGears, forKey: "announceGears") } }
    /// Shift gears yourself: three-finger swipe right and left (X and Z on a keyboard, stick clicks on a controller).
    @Published var manualGearbox: Bool { didSet { defaults.set(manualGearbox, forKey: "manualGearbox") } }
    @Published var speechOutput: SpeechOutput { didSet { defaults.set(speechOutput.rawValue, forKey: "speechOutput") } }
    /// Self-voicing: with VoiceOver off, the game reads its own menus and takes VoiceOver-style gestures.
    @Published var selfVoicing: Bool {
        didSet {
            defaults.set(selfVoicing, forKey: "selfVoicing")
            SelfVoice.shared.enabled = selfVoicing
        }
    }
    @Published var haptics: Bool { didSet { defaults.set(haptics, forKey: "haptics") } }
    @Published var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    /// 1.5: lane guidance, the drop-off beacon and the backup alarm, separate from the game volume.
    @Published var beepVolume: Double { didSet { defaults.set(beepVolume, forKey: "beepVolume") } }
    /// 1.5: rain, wipers, wet tires and thunder, as a share of the game volume (half, to start).
    @Published var weatherVolume: Double { didSet { defaults.set(weatherVolume, forKey: "weatherVolume") } }
    /// 1.5.1: towns, night, dawn and road works, as a share of the game volume.
    @Published var ambienceVolume: Double { didSet { defaults.set(ambienceVolume, forKey: "ambienceVolume") } }
    @Published var musicVolume: Double {
        didSet { defaults.set(musicVolume, forKey: "musicVolume"); MusicPlayer.shared.volume = Float(musicVolume) }
    }
    @Published var menuMusic: Bool { didSet { defaults.set(menuMusic, forKey: "menuMusic") } }
    @Published var radioOnStart: Bool { didSet { defaults.set(radioOnStart, forKey: "radioOnStart") } }
    @Published var radioSource: RadioSource {
        didSet {
            defaults.set(radioSource.rawValue, forKey: "radioSource")
            MusicPlayer.shared.source = radioSource
        }
    }
    @Published var traffic: Bool { didSet { defaults.set(traffic, forKey: "traffic") } }
    @Published var wildlife: Bool { didSet { defaults.set(wildlife, forKey: "wildlife") } }
    /// Rest stops: getting tired on long drives, and naps at truck stops.
    @Published var tiredness: Bool { didSet { defaults.set(tiredness, forKey: "tiredness") } }
    @Published var turbo: Bool { didSet { defaults.set(turbo, forKey: "turbo") } }
    @Published var docking: Bool { didSet { defaults.set(docking, forKey: "docking") } }
    @Published var radioVoices: Bool { didSet { defaults.set(radioVoices, forKey: "radioVoices") } }
    /// 1.5: how loud the dispatcher and CB truckers are.
    @Published var radioVoiceVolume: Double { didSet { defaults.set(radioVoiceVolume, forKey: "radioVoiceVolume") } }
    /// 1.5: the one-finger tap sets cruise control (joystick steering). Off: the tap does nothing; C still works.
    @Published var cruiseTap: Bool { didSet { defaults.set(cruiseTap, forKey: "cruiseTap") } }
    /// 1.5: the dispatcher offers quick deliveries during Free Drive.
    @Published var freeDriveDispatch: Bool { didSet { defaults.set(freeDriveDispatch, forKey: "freeDriveDispatch") } }
    /// 1.5.1: the game points out schools, parks and farms as you drive past.
    @Published var placesAlongRoad: Bool { didSet { defaults.set(placesAlongRoad, forKey: "placesAlongRoad") } }
    /// Show what the game says as text while driving (for deaf and hard-of-hearing players).
    @Published var captions: Bool { didSet { defaults.set(captions, forKey: "captions") } }
    /// On-screen buttons for every driving action (Voice Control, Switch Control, or anyone who prefers buttons).
    @Published var drivingButtons: Bool { didSet { defaults.set(drivingButtons, forKey: "drivingButtons") } }
    /// Which way the menus face (driving is always sideways).
    @Published var menuOrientation: MenuOrientation {
        didSet { defaults.set(menuOrientation.rawValue, forKey: "menuOrientation") }
    }
    /// The first-launch setup has been done.
    @Published var setupDone: Bool { didSet { defaults.set(setupDone, forKey: "setupDone") } }
    /// The app version a rating was last asked for (at most once per version).
    @Published var ratingAskedVersion: String { didSet { defaults.set(ratingAskedVersion, forKey: "ratingAskedVersion") } }
    /// The version whose What's New the player has seen (it shows once by itself after an update).
    @Published var whatsNewSeen: String { didSet { defaults.set(whatsNewSeen, forKey: "whatsNewSeen") } }
    @Published var weather: Bool { didSet { defaults.set(weather, forKey: "weather") } }
    @Published var tutorialDone: Bool { didSet { defaults.set(tutorialDone, forKey: "tutorialDone") } }

    init() {
        let d = UserDefaults.standard
        steeringMode = TouchSteeringMode(rawValue: d.string(forKey: "steeringMode") ?? "") ?? .tilt
        invertTilt = d.bool(forKey: "invertTilt")
        tiltRange = d.object(forKey: "tiltRange") as? Double ?? 25
        assist = SteeringAssist(rawValue: d.string(forKey: "assist") ?? "") ?? .medium
        let defaultUnits: UnitSystem = Locale.current.measurementSystem == .metric ? .metric : .imperial
        units = UnitSystem(rawValue: d.string(forKey: "units") ?? "") ?? defaultUnits
        laneGuidanceTone = d.object(forKey: "laneGuidanceTone") as? Bool ?? true
        announceSpeed = d.object(forKey: "announceSpeed") as? Bool ?? true
        announceGears = d.bool(forKey: "announceGears")
        manualGearbox = d.bool(forKey: "manualGearbox")
        speechOutput = SpeechOutput(rawValue: d.string(forKey: "speechOutput") ?? "") ?? .gameVoice
        selfVoicing = d.bool(forKey: "selfVoicing")
        haptics = d.object(forKey: "haptics") as? Bool ?? true
        let gameVolume = d.object(forKey: "volume") as? Double ?? 0.8
        volume = gameVolume
        musicVolume = d.object(forKey: "musicVolume") as? Double ?? 0.45
        // Until now the beeps followed the game volume: start them there.
        beepVolume = d.object(forKey: "beepVolume") as? Double ?? gameVolume
        weatherVolume = d.object(forKey: "weatherVolume") as? Double ?? 0.5
        ambienceVolume = d.object(forKey: "ambienceVolume") as? Double ?? 0.8
        menuMusic = d.object(forKey: "menuMusic") as? Bool ?? true
        radioOnStart = d.object(forKey: "radioOnStart") as? Bool ?? true
        let source = RadioSource(rawValue: d.string(forKey: "radioSource") ?? "") ?? .gameRadio
        radioSource = source
        MusicPlayer.shared.source = source
        traffic = d.object(forKey: "traffic") as? Bool ?? false
        wildlife = d.object(forKey: "wildlife") as? Bool ?? true
        tiredness = d.object(forKey: "tiredness") as? Bool ?? true
        turbo = d.object(forKey: "turbo") as? Bool ?? false
        docking = d.object(forKey: "docking") as? Bool ?? true
        radioVoices = d.object(forKey: "radioVoices") as? Bool ?? true
        radioVoiceVolume = d.object(forKey: "radioVoiceVolume") as? Double ?? 0.9
        cruiseTap = d.object(forKey: "cruiseTap") as? Bool ?? true
        freeDriveDispatch = d.object(forKey: "freeDriveDispatch") as? Bool ?? true
        placesAlongRoad = d.object(forKey: "placesAlongRoad") as? Bool ?? true
        tutorialDone = d.object(forKey: "tutorialDone") as? Bool ?? false
        weather = d.object(forKey: "weather") as? Bool ?? true
        menuOrientation = MenuOrientation(rawValue: d.string(forKey: "menuOrientation") ?? "") ?? .portrait
        setupDone = d.bool(forKey: "setupDone")
        whatsNewSeen = d.string(forKey: "whatsNewSeen") ?? ""
        ratingAskedVersion = d.string(forKey: "ratingAskedVersion") ?? ""
        // Follow the iPhone's own settings the first time.
        captions = d.object(forKey: "captions") as? Bool ?? UIAccessibility.isClosedCaptioningEnabled
        drivingButtons = d.object(forKey: "drivingButtons") as? Bool ?? UIAccessibility.isSwitchControlRunning
        MusicPlayer.shared.volume = Float(musicVolume)
    }
}
