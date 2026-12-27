import Foundation
import SimCore

/// Handles the Windows app's requests: a JSON object in ({"op": ...}), a JSON object out.
/// Every reply carries what to say and play ("say", "commands") and, for drives, the sound state.
final class Bridge {
    static let shared = Bridge()

    let settings = AppSettings()
    private(set) var career: CareerStore!
    var drive: DriveBridge?
    /// Recordings the Windows app has (radio voices are only played when there's a file for them).
    var availableSounds: Set<String> = []
    var radioVoicePlaying = false
    var songName: String?
    var rumble = 0.0
    var localHour = 12

    var phrases: Phrases { Phrases(units: settings.units) }

    func handle(_ request: String) -> String {
        guard let data = request.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let op = json["op"] as? String else { return reply(["error": "bad request"]) }
        var out: [String: Any]
        do {
            out = try run(op, json)
        } catch {
            out = ["error": "\(error)"]
        }
        out.merge(Out.shared.drain()) { a, _ in a }
        if Persist.changed, let data = Persist.career {
            out["careerSave"] = String(decoding: data, as: UTF8.self)
            Persist.changed = false
        }
        return reply(out)
    }

    struct Problem: Error, CustomStringConvertible { let description: String }

    private func run(_ op: String, _ json: [String: Any]) throws -> [String: Any] {
        switch op {
        case "ping":
            return ["ok": true]

        case "init":
            if let save = json["career"] as? String { Persist.career = save.data(using: .utf8) }
            if let s = json["settings"] as? [String: Any] { settings.apply(s) }
            if let sounds = json["sounds"] as? [String] { availableSounds = Set(sounds) }
            if let hour = json["hour"] as? Int { localHour = hour }
            if let lang = json["language"] as? String, let table = json["table"] as? [String: String] {
                Translator.shared.load(language: lang, table: table)
            }
            career = CareerStore()
            return ["ok": true, "menu": menu()]

        case "settings":
            if let s = json["settings"] as? [String: Any] { settings.apply(s) }
            return ["ok": true]

        case "screenReader":
            UIAccessibility.isVoiceOverRunning = json["on"] as? Bool ?? false
            return ["ok": true]

        case "menu":
            return ["menu": menu()]

        case "jobs":
            let p = phrases
            return ["jobs": career.jobs.map { job in
                ["id": job.id.uuidString, "title": "\(job.cargo.name): \(Phrases.money(job.pay))", "text": tr(p.job(job))]
            }]

        case "startDrive":
            drive?.stop()
            guard let mode = try driveMode(json) else { throw Problem(description: "no such drive") }
            let d = DriveBridge(settings: settings, career: career, drive: mode)
            drive = d
            d.start()
            return frameReply(d)

        case "frame":
            guard let d = drive else { throw Problem(description: "no drive") }
            if let actions = json["actions"] as? [String] {
                for name in actions {
                    switch name {
                    case "faster": d.faster()
                    case "slower": d.slower()
                    case "openStore": d.openStore()
                    case "help": d.feedback.speech.speak(DesktopText.keyHelp, priority: .high)
                    default: if let a = Bridge.action(name) { d.perform(a) }
                    }
                }
            }
            if json["radioVoiceDone"] as? Bool == true { radioVoicePlaying = false }
            if let speaking = json["speaking"] as? Bool { d.feedback.speech.onSpeakingChanged?(speaking) }
            if let song = json["song"] as? String { songName = song }
            let input = DrivingInput(throttle: json["throttle"] as? Double ?? 0, brake: json["brake"] as? Double ?? 0,
                                     steer: json["steer"] as? Double ?? 0)
            d.tick(dt: json["dt"] as? Double ?? 1.0 / 60, input: input)
            return frameReply(d)

        case "pause":
            drive?.pause()
            return drive.map(frameReply) ?? [:]
        case "resume":
            drive?.resume()
            return drive.map(frameReply) ?? [:]
        case "restart":
            drive?.restart()
            return drive.map(frameReply) ?? [:]
        case "endFreeDrive":
            drive?.endFreeDrive()
            return drive.map(frameReply) ?? [:]
        case "saveForLater":
            drive?.saveForLater()
            drive = nil
            return ["menu": menu()]
        case "quit":
            drive?.quit()
            drive = nil
            return ["menu": menu()]

        case "screen":
            guard let name = json["name"] as? String, let screen = Screen.named(name) else { throw Problem(description: "no such screen") }
            return Menus.shared.open(screen)
        case "choose":
            return Menus.shared.choose(json["index"] as? Int ?? -1)
        case "field":
            return Menus.shared.setField(json["index"] as? Int ?? -1, json["value"] as? String ?? "")
        case "translate":
            return ["texts": (json["texts"] as? [String] ?? []).map(tr)]
        case "raceDone":
            return Menus.shared.finishRace()
        case "duelTurnDone":
            return Menus.shared.finishDuelTurn()
        case "back":
            return Menus.shared.back()
        case "driverReport":
            return ["text": career.collectDriverEarnings().map(tr) ?? ""]
        case "achievementsUnlocked":
            return ["items": career.takeUnlocked().map { tr($0.title) + ": " + tr($0.detail) }]

        case "store":
            guard let d = drive else { throw Problem(description: "no drive") }
            _ = d
            return ["items": StoreItem.menu.map { ["id": $0.id, "text": tr("\($0.name): \(Phrases.money($0.price))")] }]
        case "buy":
            guard let d = drive, let id = json["id"] as? String, let item = StoreItem.menu.first(where: { $0.id == id }) else {
                throw Problem(description: "no such item")
            }
            d.buy(item)
            return frameReply(d)

        default:
            throw Problem(description: "unknown op \(op)")
        }
    }

    private func driveMode(_ json: [String: Any]) throws -> DriveMode? {
        switch json["mode"] as? String {
        case "tutorial": return .tutorial
        case "advancedTutorial": return .advancedTutorial
        case "practice": return .practice
        case "freeDrive": return .freeDrive
        case "continue": return career.prepareResume()
        case "duel": return Menus.shared.duelTurn()
        case "race": return Menus.shared.raceTurn()
        case "trail":
            guard let id = json["id"] as? String, let trail = Trail.all.first(where: { $0.id == id }) else { return nil }
            return .trail(trail)
        case "job":
            guard let id = json["id"] as? String, let job = career.jobs.first(where: { $0.id.uuidString == id }) else { return nil }
            return .job(job)
        default: return nil
        }
    }

    /// The main menu's status line and choices.
    func menu() -> [String: Any] {
        let s = career.state
        let fuel = Int((career.fuelLiters / career.truck.fuelCapacityLiters * 100).rounded())
        let status = ["Bank: \(Phrases.money(s.money)). Jobs delivered: \(s.jobsCompleted).",
                      "You're in \(s.currentTownName). Reputation: \(s.reputationLevel.title).",
                      s.companyName ?? "",
                      "Driving: \(s.displayName(for: career.truck)). Fuel \(fuel) percent."].filter { !$0.isEmpty }.map(tr)
        return ["money": tr("Bank: \(Phrases.money(s.money))"), "town": s.currentTownName, "status": status,
                "truck": s.truck.name, "hasSavedDrive": s.savedDrive != nil, "tutorialDone": settings.tutorialDone,
                "turbo": settings.turbo, "freeDriveHint": tr("Roam the map from \(s.currentTownName) as long as you like. Pays \(Phrases.money(Int(Payout.freeDriveRatePerKm))) per kilometer.")]
    }

    private func frameReply(_ d: DriveBridge) -> [String: Any] {
        let s = d.session
        let audio = d.feedback.audio
        var out: [String: Any] = [
            "synth": audio.state.dictionary,
            "ambience": audio.ambience.mapValues { Double($0) },
            "traffic": audio.traffic,
            "rumble": rumble,
            "paused": d.isPaused,
            "inStore": d.inStore,
            "storeOpen": d.storeIsOpen,
            "view": viewState(s),
        ]
        if d.isPaused { out["tripStatus"] = tr(d.tripStatus) }
        if let summary = d.finished {
            var results: [String: Any] = ["text": tr(phrases.arrived(summary))]
            if let payout = d.payout {
                results["payout"] = payout.lines.map { ["label": tr($0.label), "amount": $0.amount] }
                results["total"] = payout.total
                results["news"] = payout.news.map(tr)
            }
            out["finished"] = results
        }
        return out
    }

    /// What the on-screen picture shows (for sighted players; never needed to play).
    private func viewState(_ s: DrivingSession) -> [String: Any] {
        let t = s.truck
        let engine: String
        switch t.engine { case .off: engine = "off"; case .starting: engine = "starting"; case .running: engine = "running" }
        let signal: String
        switch t.signal { case .off: signal = "off"; case .on(.left): signal = "left"; case .on(.right): signal = "right" }
        return ["speed": t.speed, "lateral": t.lateralOffset, "heading": t.headingError, "position": t.position,
                "engine": engine, "gear": t.gearIndex + 1, "rpm": t.rpm, "signal": signal,
                "fuel": t.fuelLiters / s.spec.fuelCapacityLiters, "laneWidth": s.road.laneWidth,
                "curve": s.road.curvature(at: t.position + 60), "units": settings.units.rawValue,
                "vehicle": s.spec.name, "remaining": s.remaining ?? -1,
                "traffic": s.traffic.map { ["ahead": $0.position - t.position, "lane": $0.lane, "oncoming": $0.oncoming,
                                            "truck": $0.kind == .truck] }]
    }

    static func action(_ name: String) -> DrivingAction? {
        switch name {
        case "toggleEngine": return .toggleEngine
        case "signalLeft": return .signal(.left)
        case "signalRight": return .signal(.right)
        case "cancelSignal": return .cancelSignal
        case "horn": return .horn
        case "dashboard": return .speakDashboard
        case "roadAhead": return .speakRoadAhead
        case "aroundMe": return .speakAroundMe
        case "shiftUp": return .shiftUp
        case "shiftDown": return .shiftDown
        case "pause": return .pause
        case "skipDocking": return .skipDocking
        case "cruise": return .toggleCruise
        case "fourWheelDrive": return .toggleFourWheelDrive
        case "siren": return .toggleSiren
        case "radio": return .toggleRadio
        case "nextSong": return .nextSong
        case "previousSong": return .previousSong
        default: return nil
        }
    }

    func reply(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return "{\"error\":\"encode\"}" }
        return String(decoding: data, as: UTF8.self)
    }
}
