import SwiftUI

/// Settings, Voice Pack: download Kokoro, pick a voice, hear it, set its speed, or delete it.
struct VoicePackView: View {
    @ObservedObject private var pack = VoicePack.shared
    @State private var speed = LiveVoice.speed
    @State private var keepUp = LiveVoice.keepUp

    var body: some View {
        List {
            Section {
                Text(status)
                switch pack.state {
                case .unsupported:
                    EmptyView()
                case .notDownloaded, .failed:
                    Button("Download the Voice Pack, 326 megabytes") { pack.download() }
                        .font(.title3.bold())
                case .downloading:
                    Button("Cancel the download", role: .destructive) { pack.cancel() }
                case .checking:
                    EmptyView()
                case .ready:
                    Toggle("Use the Voice Pack", isOn: $pack.on)
                        .font(.title3.bold())
                }
            } footer: {
                Text("A natural voice that reads everything the game says, made on your phone by Kokoro, the same engine as Dungeon Descent's narrator Lewis. It downloads once (326 megabytes, Wi-Fi is best) and then works without internet. Without it, the game uses your phone's voice.")
            }

            if pack.state == .ready {
                Section {
                    Picker("Voice", selection: $pack.voiceID) {
                        ForEach(VoicePack.voices) { v in
                            Text("\(v.name), \(v.about)").tag(v.id)
                        }
                    }
                    Button("Hear this voice") {
                        LiveVoice.shared.stop()
                        LiveVoice.shared.speak("Hi, I'm \(pack.voice.name). Engine running. Turn left in 300 meters. You earned $1,250.", test: true)
                    }
                    Picker("Speed", selection: $speed) {
                        ForEach(LiveVoice.speeds, id: \.0) { s in Text(s.1).tag(s.0) }
                    }
                    .onChange(of: speed) { _, v in LiveVoice.speed = v }
                    Toggle("Keep up", isOn: $keepUp)
                        .onChange(of: keepUp) { _, v in LiveVoice.keepUp = v }
                        .accessibilityHint("A new line replaces what the voice hasn't said yet, so it always talks about what's happening now.")
                } header: {
                    Text("Voice")
                }
                if let report = pack.report {
                    Section { Text(report) }
                }
                Section {
                    Button("Delete the Voice Pack", role: .destructive) { pack.delete() }
                } footer: {
                    Text("Frees 326 megabytes. You can download it again any time.")
                }
            }
        }
        .navigationTitle("Voice Pack")
        .onAppear { pack.refresh() }
    }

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
