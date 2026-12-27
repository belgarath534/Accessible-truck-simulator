import Foundation
import SimCore

/// The player's settings, kept by the Windows app and sent with each new drive. Same names as the iPhone's.
final class AppSettings {
    var steeringMode: TouchSteeringMode = .joystick
    var assist: SteeringAssist = .medium
    var units: UnitSystem = .imperial
    var laneGuidanceTone = true
    var announceSpeed = true
    var announceGears = false
    var manualGearbox = false
    var speechOutput: SpeechOutput = .gameVoice
    var haptics = true
    var volume = 0.8
    var beepVolume = 0.8
    var weatherVolume = 0.5
    var ambienceVolume = 0.8
    var musicVolume = 0.45
    var radioOnStart = true
    var traffic = false
    var wildlife = true
    var tiredness = true
    var turbo = false
    var docking = true
    var radioVoices = true
    var radioVoiceVolume = 0.9
    var cruiseTap = true
    var freeDriveDispatch = true
    var placesAlongRoad = true
    var captions = false
    var weather = true
    var tutorialDone = false
    var ratingAskedVersion = ""

    func apply(_ d: [String: Any]) {
        if let v = d["assist"] as? String, let a = SteeringAssist(rawValue: v) { assist = a }
        if let v = d["units"] as? String, let u = UnitSystem(rawValue: v) { units = u }
        func bool(_ key: String, _ set: (Bool) -> Void) { if let v = d[key] as? Bool { set(v) } }
        func num(_ key: String, _ set: (Double) -> Void) { if let v = d[key] as? Double { set(v) } else if let v = d[key] as? Int { set(Double(v)) } }
        bool("laneGuidanceTone") { laneGuidanceTone = $0 }
        bool("announceSpeed") { announceSpeed = $0 }
        bool("announceGears") { announceGears = $0 }
        bool("manualGearbox") { manualGearbox = $0 }
        bool("haptics") { haptics = $0 }
        bool("radioOnStart") { radioOnStart = $0 }
        bool("traffic") { traffic = $0 }
        bool("wildlife") { wildlife = $0 }
        bool("tiredness") { tiredness = $0 }
        bool("turbo") { turbo = $0 }
        bool("docking") { docking = $0 }
        bool("radioVoices") { radioVoices = $0 }
        bool("freeDriveDispatch") { freeDriveDispatch = $0 }
        bool("placesAlongRoad") { placesAlongRoad = $0 }
        bool("captions") { captions = $0 }
        bool("weather") { weather = $0 }
        bool("tutorialDone") { tutorialDone = $0 }
        num("volume") { volume = $0 }
        num("beepVolume") { beepVolume = $0 }
        num("weatherVolume") { weatherVolume = $0 }
        num("ambienceVolume") { ambienceVolume = $0 }
        num("musicVolume") { musicVolume = $0 }
        num("radioVoiceVolume") { radioVoiceVolume = $0 }
    }
}

/// What the Windows version says about its controls (the iPhone's talk about gestures).
enum DesktopText {
    static let controls = "Up arrow or W to speed up, Down arrow or S to brake, Left and Right arrows or A and D to steer. Press N to start the engine, I for the dashboard, and Escape to pause. Press slash or F1 for all the keys."
}

extension DesktopText {
    /// Every key, like the iPhone's keyboard help (slash or F1).
    static let keyHelp = "Keys: Up or W to accelerate, Down or S to brake, Left and Right or A and D to steer. Left and right bracket for the turn signals, Backspace cancels the signal. N starts or stops the engine. C or Space for cruise control, equals and minus for 10 faster or slower. 4 switches four-wheel drive on the Pickup, SUV and Four-Wheeler. L turns the lights and siren on or off in the Police Car, Ambulance and Fire Truck. I reads the dashboard, G the road ahead, E what's around me. H horn. X and Z shift up and down with the manual gearbox. K skips docking. R radio on or off, comma and period change the song. Enter goes into the truck stop store when you're stopped there. Escape pauses. Slash or F1 repeats this list."
}
