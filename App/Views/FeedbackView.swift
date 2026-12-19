import SwiftUI
import UIKit

/// Send Feedback: type a message and it's sent straight to the developer by email (the same form
/// Dungeon Descent uses), with the game version and device filled in. No account needed.
struct FeedbackView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case bug = "Something's broken", idea = "An idea", other = "Something else"
        var id: String { rawValue }
        var label: String { self == .bug ? "bug" : self == .idea ? "idea" : "feedback" }
    }

    @State private var kind = Kind.bug
    @State private var message = ""
    @State private var email = ""
    @State private var sending = false
    @State private var status = ""
    @FocusState private var messageFocused: Bool

    static let endpoint = URL(string: "https://formspree.io/f/mkjnkenn")!
    /// Ideas go by email from the player's Mail app (the form has a monthly limit, saved for bugs).
    static let ideasEmail = "support@dungen-descent.org"
    @Environment(\.openURL) private var openURL

    private var details: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let device = UIDevice.current
        return "Game \(version) (\(build)), \(device.model), iOS \(device.systemVersion)"
    }

    var body: some View {
        Form {
            Section {
                SVPicker("What is it about?", selection: $kind, options: Kind.allCases.map { ($0, $0.rawValue) })
                TextEditor(text: $message)
                    .frame(minHeight: 140)
                    .focused($messageFocused)
                    .accessibilityLabel("Your message")
                    .modifier(SVItemModifier(label: "Your message", value: message.isEmpty ? "empty" : message,
                                             hint: "Tell us what happened or what you'd like. Double tap to type.",
                                             role: "text field", traits: [],
                                             activate: { messageFocused = true; SelfVoice.shared.startedTyping() },
                                             increment: nil, decrement: nil))
                    .onChange(of: message) { old, new in SelfVoice.shared.echoTyping(old: old, new: new, editing: messageFocused) }
                SVTextField("Your email (optional)", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityHint("Add it if you'd like an answer.")
            } footer: {
                if kind == .idea {
                    SVText("Ideas open your Mail app with your message ready to send. This is a trucking game: ideas about trucks, roads, jobs, towns and accessibility can make it in. Planes, trains, boats and other kinds of games won't be added.")
                } else {
                    SVText("Send goes straight to the developer, with your game version filled in. No account needed. Add your email if you'd like an answer.")
                }
            }
            Section {
                SVButton(sending ? "Sending..." : (kind == .idea ? "Send by Email" : "Send")) { kind == .idea ? sendIdeaByEmail() : send() }
                    .disabled(sending || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !status.isEmpty {
                    SVText(status)
                }
            }
        }
        .navigationTitle("Send Feedback")
        .svScreen("Send Feedback")
    }

    /// Opens Mail with the idea filled in. Without a mail account, falls back to the form.
    private func sendIdeaByEmail() {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = Self.ideasEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: "Accessible Truck Simulator idea"),
                            URLQueryItem(name: "body", value: text + "\n\n---\n" + details)]
        guard let url = parts.url else { return send() }
        openURL(url) { opened in
            if opened {
                status = "Your Mail app is open with your idea. Send it from there. Thank you!"
                SelfVoice.announce(status)
            } else {
                send()
            }
        }
    }

    private func send() {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        status = ""
        let typed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        var body: [String: String] = ["game": "Accessible Truck Simulator", "type": kind.label, "message": text,
                                      "platform": "ios", "details": details,
                                      "_subject": "Accessible Truck Simulator \(kind.label)"]
        if typed.contains("@") && typed.contains(".") {
            body["email"] = typed
            body["_replyto"] = typed
        }
        Task { @MainActor in
            var req = URLRequest(url: Self.endpoint)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            let response = try? await URLSession.shared.data(for: req)
            let ok = (response?.1 as? HTTPURLResponse).map { (200...299).contains($0.statusCode) } ?? false
            sending = false
            if ok { message = "" }
            status = ok ? "Sent. Thank you!" : "Couldn't send. Check your connection and try again."
            SelfVoice.announce(ok ? "Feedback sent. Thank you!" : status)
        }
    }
}
