import SwiftUI

/// Settings, Voice Pack: download Kokoro, pick a voice, hear it, set its speed, or delete it.
struct VoicePackView: View {
    @ObservedObject private var pack = VoicePack.shared
    @State private var speed = LiveVoice.speed
    @State private var keepUp = LiveVoice.keepUp

    var body: some View {
        List {
            Section {
                SVText(status)
                switch pack.state {
                case .unsupported:
                    EmptyView()
                case .notDownloaded, .failed:
                    SVButton("Download the Voice Pack, 326 megabytes", font: .title3.bold()) { pack.download() }
                case .downloading:
                    SVButton("Cancel the download", role: .destructive) { pack.cancel() }
                case .checking:
                    EmptyView()
                case .ready:
                    SVToggle("Use the Voice Pack", isOn: $pack.on, font: .title3.bold())
                }
            } footer: {
                SVText(Self.about)
            }

            if pack.state == .ready {
                Section {
                    SVPicker("Voice", selection: $pack.voiceID,
                             options: VoicePack.voices.map { ($0.id, "\($0.name), \($0.about)") })
                    SVButton("Hear this voice") {
                        LiveVoice.shared.stop()
                        LiveVoice.shared.speak("Hi, I'm \(pack.voice.name). Engine running. Turn left in 300 meters. You earned $1,250.", test: true)
                    }
                    SVPicker("Speed", selection: $speed, options: LiveVoice.speeds)
                        .onChange(of: speed) { _, v in LiveVoice.speed = v }
                    SVToggle("Keep up", isOn: $keepUp, hint: "A new line replaces what the voice hasn't said yet, so it always talks about what's happening now.")
                        .onChange(of: keepUp) { _, v in LiveVoice.keepUp = v }
                } header: {
                    SVHeader("Voice")
                }
                if let report = pack.report {
                    Section { SVText(report) }
                }
                Section {
                    SVButton("Delete the Voice Pack", role: .destructive) { pack.delete() }
                } footer: {
                    SVText("Frees 326 megabytes. You can download it again any time.")
                }
            }
        }
        .navigationTitle("Voice Pack")
        .svScreen("Voice Pack")
        .onAppear { pack.refresh() }
    }

    private static let about = "A natural voice that reads everything the game says, made on your phone by Kokoro, the same engine as Dungeon Descent's narrator Lewis. It downloads once (326 megabytes, Wi-Fi is best) and then works without internet. Without it, the game uses your phone's voice."

    private var status: String {
        switch pack.state {
        case .unsupported: return "The Voice Pack needs an iPhone or iPad."
        case .notDownloaded: return "Not downloaded."
        case let .downloading(p): return "Downloading, \(Int(p * 100)) percent."
        case .checking: return "Checking the download."
        case .ready: return pack.on ? "Ready, and on. \(pack.voice.name) reads the game." : "Downloaded, and off."
        case let .failed(why): return "The download didn't finish: \(why)"
        }
    }
}
