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

    static let endpoint = URL(string: "https://formspree.io/f/mkjnkenn")!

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
                Picker("What is it about?", selection: $kind) {
                    ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                TextEditor(text: $message)
                    .frame(minHeight: 140)
                    .accessibilityLabel("Your message")
                    .accessibilityHint("Tell us what happened or what you'd like.")
                TextField("Your email (optional)", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityHint("Add it if you'd like an answer.")
            } footer: {
                Text("Send goes straight to the developer, with your game version filled in. No account needed. Add your email if you'd like an answer.")
            }
            Section {
                Button(sending ? "Sending..." : "Send") { send() }
                    .disabled(sending || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !status.isEmpty {
                    Text(status)
                }
            }
        }
        .navigationTitle("Send Feedback")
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
            UIAccessibility.post(notification: .announcement, argument: ok ? "Feedback sent. Thank you!" : status)
        }
    }
}
