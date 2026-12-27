import Foundation
import SimCore

/// Handles the Windows version's requests. Every reply is a JSON object.
final class Bridge {
    static let shared = Bridge()

    var session: DrivingSession?
    var phrases = Phrases(units: .metric)

    func handle(_ request: String) -> String {
        guard let data = request.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let op = json["op"] as? String else { return reply(["error": "bad request"]) }
        switch op {
        case "ping":
            return reply(["ok": true])
        case "newPractice":
            let s = DrivingSession(spec: .starter, road: .practiceLoop,
                                   goal: .destination(name: "Practice drive", distance: Road.practiceLoop.totalLength), seed: 1)
            session = s
            return reply(["ok": true])
        case "perform":
            guard let s = session, let name = json["action"] as? String, let action = Bridge.action(name) else {
                return reply(["error": "no session or action"])
            }
            return reply(["events": s.perform(action).map(Bridge.describe)])
        case "step":
            guard let s = session else { return reply(["error": "no session"]) }
            let input = DrivingInput(throttle: json["throttle"] as? Double ?? 0, brake: json["brake"] as? Double ?? 0,
                                     steer: json["steering"] as? Double ?? 0)
            var events: [[String: Any]] = []
            let steps = max(1, json["steps"] as? Int ?? 1)
            for _ in 0..<steps { events += s.step(dt: 1.0 / 60, input: input).map(Bridge.describe) }
            return reply(["events": events, "state": state(s)])
        default:
            return reply(["error": "unknown op \(op)"])
        }
    }

    func state(_ s: DrivingSession) -> [String: Any] {
        ["speed": s.truck.speed, "position": s.truck.position, "rpm": s.truck.rpm,
         "engine": String(describing: s.truck.engine), "remaining": s.remaining ?? -1]
    }

    static func action(_ name: String) -> DrivingAction? {
        switch name {
        case "toggleEngine": return .toggleEngine
        case "horn": return .horn
        case "signalLeft": return .signal(.left)
        case "signalRight": return .signal(.right)
        case "cancelSignal": return .cancelSignal
        default: return nil
        }
    }

    /// An event as {type, detail}: the case name and its full description.
    static func describe(_ e: SimEvent) -> [String: Any] {
        let full = String(describing: e)
        let type = full.split(separator: "(", maxSplits: 1).first.map(String.init) ?? full
        return ["type": type, "detail": full]
    }

    func reply(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return "{\"error\":\"encode\"}" }
        return String(decoding: data, as: UTF8.self)
    }
}
