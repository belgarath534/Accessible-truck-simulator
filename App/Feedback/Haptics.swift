import CoreHaptics
import GameController
import QuartzCore

/// Engine vibration that follows RPM and load, plus jolts for the rumble strip and crashes.
/// 1.5: game controllers that can vibrate (Xbox, PlayStation, many MFi pads) rumble too, the same as the
/// phone, so joystick players feel the road in their hands.
final class Haptics {
    var enabled = true

    /// One thing that vibrates: the phone, or a controller's handles.
    private final class Output {
        let engine: CHHapticEngine
        var rumble: CHHapticAdvancedPatternPlayer?
        /// iOS stops a haptic engine when the game goes to the background (or for other reasons); it's started
        /// again on the next update, so vibration comes back by itself.
        var needsRestart = false
        weak var controller: GCController?
        let isController: Bool

        init(engine: CHHapticEngine, controller: GCController?) {
            self.engine = engine
            self.controller = controller
            isController = controller != nil
            engine.isAutoShutdownEnabled = false
            engine.playsHapticsOnly = true
            engine.resetHandler = { [weak self] in
                try? self?.engine.start()
                self?.makeContinuousPlayer()
            }
            engine.stoppedHandler = { [weak self] _ in
                DispatchQueue.main.async { self?.needsRestart = true }
            }
        }

        func start() -> Bool {
            guard (try? engine.start()) != nil else { return false }
            makeContinuousPlayer()
            return true
        }

        func stop() {
            try? rumble?.stop(atTime: CHHapticTimeImmediate)
            engine.stop()
            rumble = nil
        }

        func makeContinuousPlayer() {
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
            ], relativeTime: 0, duration: 30)
            do {
                let pattern = try CHHapticPattern(events: [event], parameters: [])
                let player = try engine.makeAdvancedPlayer(with: pattern)
                player.loopEnabled = true
                try player.start(atTime: CHHapticTimeImmediate)
                rumble = player
                set(intensity: 0, sharpness: 0.2)
            } catch {
                rumble = nil
            }
        }

        func set(intensity: Float, sharpness: Float) {
            if needsRestart {
                guard (try? engine.start()) != nil else { return }
                needsRestart = false
                makeContinuousPlayer()
            }
            try? rumble?.sendParameters([
                CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: intensity, relativeTime: 0),
                CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: sharpness, relativeTime: 0),
            ], atTime: CHHapticTimeImmediate)
        }

        func play(_ events: [CHHapticEvent]) {
            if let pattern = try? CHHapticPattern(events: events, parameters: []),
               let player = try? engine.makePlayer(with: pattern) {
                try? player.start(atTime: CHHapticTimeImmediate)
            }
        }
    }

    private var outputs: [Output] = []
    private var running = false
    private var observers: [NSObjectProtocol] = []
    private var lastUpdate: CFTimeInterval = 0

    /// The phone can vibrate, or a controller that can is connected.
    var isSupported: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics || GCController.controllers().contains { $0.haptics != nil }
    }

    func start() {
        guard enabled, !running else { return }
        running = true
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics, let engine = try? CHHapticEngine() {
            let phone = Output(engine: engine, controller: nil)
            if phone.start() { outputs.append(phone) }
        }
        GCController.controllers().forEach { addController($0) }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            if let c = note.object as? GCController { self?.addController(c) }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            guard let c = note.object as? GCController else { return }
            self?.outputs.removeAll { out in
                guard out.controller === c else { return false }
                out.stop()
                return true
            }
        })
    }

    func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        outputs.forEach { $0.stop() }
        outputs = []
        running = false
    }

    /// A controller's handles (both motors), if it can vibrate.
    private func addController(_ c: GCController) {
        guard running, enabled, !outputs.contains(where: { $0.controller === c }), let haptics = c.haptics,
              let engine = haptics.createEngine(withLocality: .handles) ?? haptics.createEngine(withLocality: .default)
        else { return }
        let out = Output(engine: engine, controller: c)
        if out.start() { outputs.append(out) }
    }

    /// Call every frame; rate-limited internally.
    func update(engineRunning: Bool, rpmFraction: Double, load: Double, onRumbleStrip: Bool) {
        guard enabled, !outputs.isEmpty else { return }
        let now = CACurrentMediaTime()
        guard now - lastUpdate > 0.05 else { return }
        lastUpdate = now
        var intensity: Float = engineRunning ? Float(0.06 + 0.18 * load + 0.06 * rpmFraction) : 0
        var sharpness: Float = Float(0.1 + 0.3 * rpmFraction)
        if onRumbleStrip {
            intensity = max(intensity, 0.75)
            sharpness = 0.7
        }
        for out in outputs {
            // Controller motors barely turn at the phone's low settings: a little more, so the engine is felt.
            let i = !out.isController || intensity == 0 ? intensity : min(1, intensity * 1.6 + 0.05)
            out.set(intensity: i, sharpness: sharpness)
        }
    }

    func tap(intensity: Float, sharpness: Float) {
        guard enabled else { return }
        let params = [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ]
        for out in outputs {
            // A single click is too short for a controller's motors to spin up: a short buzz instead.
            out.play([out.isController
                ? CHHapticEvent(eventType: .hapticContinuous, parameters: params, relativeTime: 0, duration: 0.12)
                : CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: 0)])
        }
    }

    func crash() {
        guard enabled else { return }
        let events = [
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 1),
            ], relativeTime: 0),
            CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.8),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
            ], relativeTime: 0.05, duration: 0.8),
        ]
        outputs.forEach { $0.play(events) }
    }
}
