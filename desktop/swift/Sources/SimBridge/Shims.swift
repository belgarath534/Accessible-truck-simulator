import Foundation
import SimCore

// Stand-ins for the iPhone frameworks the shared code uses. Instead of playing sound or speaking, they record
// what to do, and the bridge hands that to the Windows app (Web Audio and the screen reader or speech).

// MARK: SwiftUI's observation (nothing observes on Windows)

protocol ObservableObject: AnyObject {}

@propertyWrapper
struct Published<Value> {
    var wrappedValue: Value
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}

// MARK: What the Windows app should do

/// Collects speech, sounds and other commands until the bridge's reply drains them.
final class Out {
    static let shared = Out()
    var say: [[String: Any]] = []
    var commands: [[String: Any]] = []

    func command(_ name: String, _ fields: [String: Any] = [:]) {
        var c = fields
        c["cmd"] = name
        commands.append(c)
    }

    func drain() -> [String: Any] {
        defer { say = []; commands = [] }
        return ["say": say, "commands": commands]
    }
}

/// The career save: loaded from the Windows app before the career store is made, and handed back after each change.
enum Persist {
    static var career: Data?
    static var changed = false
    static func saveCareer(_ data: Data) {
        career = data
        changed = true
    }
}

enum GameCenter {
    static let shared = GameCenterStub()
}

final class GameCenterStub {
    func submitScores(_ state: CareerState) {}
    func report(_ achievements: [Achievement]) {}
    func sync(_ state: CareerState) {}
}

/// The Windows app says whether a screen reader is running; it reads the results screen itself then.
enum UIAccessibility {
    static var isVoiceOverRunning = false
}

enum ScreenshotMode {
    static let isOn = false
}

/// The player's language for everything shown or said.
func tr(_ text: String) -> String { Translator.shared.translate(text) }

// MARK: Speech

enum SpeechPriority: String {
    case low, normal, high
}

enum SpeechOutput: String, CaseIterable {
    case gameVoice, voiceOver
}

final class Announcer {
    var output: SpeechOutput = .gameVoice
    var onSpeakingChanged: ((Bool) -> Void)?
    var onCaption: ((String) -> Void)?

    func batch(_ body: () -> Void) { body() }

    func speak(_ text: String, priority: SpeechPriority = .normal) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        Out.shared.say.append(["text": tr(clean), "priority": priority.rawValue])
    }

    func stop() { Out.shared.command("stopSpeech") }
}

// MARK: Vibration (a game controller's rumble on Windows)

final class Haptics {
    var enabled = true
    func start() {}
    func stop() {}
    func update(engineRunning: Bool, rpmFraction: Double, load: Double, onRumbleStrip: Bool) {
        Bridge.shared.rumble = enabled ? (onRumbleStrip ? 0.6 : (engineRunning ? 0.05 + 0.15 * load : 0)) : 0
    }
    func tap(intensity: Float, sharpness: Float) {
        guard enabled else { return }
        Out.shared.command("tap", ["intensity": Double(intensity), "sharpness": Double(sharpness)])
    }
    func crash() { tap(intensity: 1, sharpness: 1) }
}

// MARK: Sound

/// Everything the synthesizer needs each frame, the same fields as the iPhone's SynthState.
final class SynthState {
    var rpm: Float = 0, load: Float = 0, engineRunning = false, cranking = false
    var cylinders: Float = 6, maxRPM: Float = 2_100, speed: Float = 0
    var rumble: Float = 0, rumblePan: Float = 0, laneOffset: Float = 0, laneToneEnabled = true
    var beepVolume: Float = 1, radioVoiceVolume: Float = 0.9, weatherVolume: Float = 0.5, ambienceVolume: Float = 0.8
    var signalOn = false, hornSeconds: Float = 0, pumping = false, siren = false, backupAlarm = false
    var engineBrake = false, beaconDistance: Float = -1_000, crackleSeconds: Float = 0, carHornSeconds: Float = 0
    var crashSeconds: Float = 0, shiftSeconds: Float = 0, volume: Float = 0.8, muted = false
    var useSampledEngine = false, hasStartSample = false
    var pitch: Float = 1, roughness: Float = 0.3, turboAmount: Float = 0.3, bark: Float = 0.2, lope: Float = 0.1
    var electric = false, rain: Float = 0, thunderSeconds: Float = 0

    var dictionary: [String: Any] {
        ["rpm": rpm, "load": load, "engineRunning": engineRunning, "cranking": cranking, "cylinders": cylinders,
         "maxRPM": maxRPM, "speed": speed, "rumble": rumble, "rumblePan": rumblePan, "laneOffset": laneOffset,
         "laneToneEnabled": laneToneEnabled, "beepVolume": beepVolume, "radioVoiceVolume": radioVoiceVolume,
         "weatherVolume": weatherVolume, "ambienceVolume": ambienceVolume, "signalOn": signalOn, "pumping": pumping,
         "siren": siren, "backupAlarm": backupAlarm, "engineBrake": engineBrake, "beaconDistance": beaconDistance,
         "volume": volume, "muted": muted, "pitch": pitch, "roughness": roughness, "turbo": turboAmount, "bark": bark,
         "lope": lope, "electric": electric]
    }
}

/// The iPhone's AudioSynth, as commands for the Windows app's Web Audio.
final class AudioSynth {
    let state = SynthState()
    var truckSounds = true
    /// Set by the Windows app while a recorded radio voice plays.
    var radioVoicePlaying: Bool { Bridge.shared.radioVoicePlaying }
    var ambience: [String: Float] = [:]
    var traffic: [[String: Any]] = []
    var weather: Weather = .clear

    func start(sound: EngineSound = .recorded, idleRPM: Float = 600, maxRPM: Float = 2_100, horn: String = "horn") {
        state.pitch = Float(sound.pitch)
        state.roughness = Float(sound.roughness)
        state.turboAmount = Float(sound.turbo)
        state.bark = Float(sound.bark)
        state.lope = Float(sound.lope)
        state.electric = sound.electric
        state.maxRPM = maxRPM
        state.muted = false
        Out.shared.command("audioStart", ["recorded": sound.recorded, "loopFile": sound.loopFile ?? "",
                                          "electric": sound.electric, "idleRPM": idleRPM, "maxRPM": maxRPM,
                                          "horn": horn, "truckSounds": truckSounds])
        setWeather(weather)
    }

    func stop() { Out.shared.command("audioStop") }

    func update(truck: TruckState, spec: TruckSpec) {
        state.rpm = Float(truck.rpm)
        state.load = Float(truck.engineLoad)
        state.engineRunning = truck.engine == .running
        if case .starting = truck.engine { state.cranking = true } else { state.cranking = false }
        state.cylinders = Float(spec.cylinders)
        state.maxRPM = Float(spec.maxRPM)
        state.speed = Float(truck.speed)
        state.laneOffset = Float(truck.lateralOffset)
        state.signalOn = truck.signal != .off
    }

    func setAmbience(_ targets: [String: Float]) { ambience = targets }

    @discardableResult
    func playRadioVoice(_ name: String, done: @escaping () -> Void) -> Bool {
        guard !state.muted, Bridge.shared.availableSounds.contains(name) else { return false }
        Bridge.shared.radioVoicePlaying = true
        Out.shared.command("radioVoice", ["name": name])
        return true
    }

    func playEffect(_ name: String, volume: Float = 1, pan: Float = 0) {
        guard !state.muted else { return }
        Out.shared.command("effect", ["name": name, "volume": volume, "pan": pan])
    }

    func engineStarting() { if truckSounds { playEffect("engine_start") } else { trigger("starter") } }
    func engineStopped() { if truckSounds { playEffect("engine_stop") } }
    func airBrake() { if truckSounds { playEffect("air_brake", volume: 0.8) } }

    func setRumble(_ side: Side?) {
        state.rumble = side == nil ? 0 : 1
        if let side { state.rumblePan = side == .left ? -0.9 : 0.9 }
    }

    func honk() { Out.shared.command("horn") }
    func crash() { trigger("crash") }
    /// 1.6: the recording for this kind of crash (the synthesized crash when it's missing).
    func crash(_ reason: CrashReason) {
        guard !state.muted else { return }
        Out.shared.command("crash", ["name": reason.soundFile])
    }
    func setMuted(_ muted: Bool) {
        state.muted = muted
        Out.shared.command("muted", ["muted": muted])
    }
    func thunder() { Out.shared.command("thunder") }
    func setWeather(_ weather: Weather) {
        self.weather = weather
        Out.shared.command("weather", ["weather": weather.rawValue])
    }
    func policeRadio() { trigger("policeRadio") }
    func oncomingCarHorn() { trigger("carHorn") }
    func gearShift() { trigger("shift") }
    func setLaneGuidance(offset: Double) { state.laneOffset = Float(offset) }

    func updateTraffic(_ sounds: [TrafficSound]) {
        traffic = sounds.prefix(8).map {
            ["id": $0.id, "distance": $0.distance, "lateral": $0.lateral, "closingSpeed": $0.closingSpeed,
             "truck": $0.kind == .truck]
        }
    }

    private func trigger(_ name: String) { Out.shared.command("trigger", ["name": name]) }
}

// MARK: Music

enum RadioSource: String, CaseIterable {
    case gameRadio, myMusic, appleMusic, otherApp
}

/// The truck radio and the menu music, played by the Windows app.
final class MusicPlayer {
    static let shared = MusicPlayer()
    enum Mode { case off, menu, radio }
    var mode: Mode = .off
    var source: RadioSource = .gameRadio
    var weatherForDJ: Weather = .clear
    var onDJ: ((RadioLine) -> Void)?
    var volume: Float = 0.5
    var hasRadio: Bool { true }
    var currentSongName: String? { Bridge.shared.songName }

    func playMenu() { mode = .menu; Out.shared.command("music", ["action": "menu"]) }
    func startRadio() { mode = .radio; Out.shared.command("music", ["action": "radio"]) }
    func nextSong() { Out.shared.command("music", ["action": "next"]) }
    func previousSong() { Out.shared.command("music", ["action": "previous"]) }
    func stop() { mode = .off; Out.shared.command("music", ["action": "stop"]) }
    func setDucked(_ duck: Bool) { Out.shared.command("music", ["action": duck ? "duck" : "unduck"]) }
    func setPaused(_ paused: Bool) { Out.shared.command("music", ["action": paused ? "pause" : "resume"]) }
}

// MARK: Grand Central Dispatch (everything runs on the one WebAssembly thread)

struct DispatchQueue {
    static let main = DispatchQueue()
    func async(execute work: @escaping () -> Void) { work() }
}
