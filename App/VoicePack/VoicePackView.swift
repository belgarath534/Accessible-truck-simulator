import SwiftUI
import SimCore

/// Settings, Voice Pack: download Kokoro, pick a voice, hear it, set its speed, or delete it.
struct VoicePackView: View {
    @ObservedObject private var pack = VoicePack.shared
    @State private var speed = LiveVoice.speed
    @State private var keepUp = LiveVoice.keepUp
    @State private var volume = LiveVoice.voiceVolume

    private func sample(_ v: VoicePack.Voice) {
        LiveVoice.shared.stop()
        LiveVoice.shared.speak("Hi, I'm \(v.name). Engine running. Turn left in 300 meters. You earned $1,250.", test: true)
    }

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
                    SVPicker("Read the game with", selection: $pack.on,
                             options: [(true, "Kokoro voice: \(pack.voice.name)"), (false, "Phone voice")])
                        .font(.title3.bold())
                }
            } footer: {
                SVText(Self.about)
            }

            if pack.state == .ready {
                Section {
                    ForEach(VoicePack.voices) { v in
                        let chosen = v.id == pack.voiceID
                        Button {
                            pack.voiceID = v.id
                            sample(v)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(v.name).font(.headline)
                                    Text(tr(v.about)).font(.subheadline)
                                }
                                Spacer()
                                if chosen { Image(systemName: "checkmark").accessibilityHidden(true) }
                            }
                        }
                        .foregroundStyle(.primary)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(v.name), \(v.about)")
                        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : [.isButton])
                        .modifier(SVItemModifier(label: "\(v.name), \(v.about)", value: chosen ? "selected" : "",
                                                 hint: "Double tap to choose this voice and hear it.", role: "button",
                                                 traits: .button, activate: { pack.voiceID = v.id; sample(v) },
                                                 increment: nil, decrement: nil))
                    }
                    SVSlider("Voice volume", value: $volume, hint: "Turn it up to hear the voice over the radio and rain. Above half, the voice is boosted louder than normal.")
                        .onChange(of: volume) { _, v in LiveVoice.voiceVolume = v }
                    SVButton("Hear the volume") { sample(pack.voice) }
                    SVPicker("Speed", selection: $speed, options: LiveVoice.speeds)
                        .onChange(of: speed) { _, v in LiveVoice.speed = v }
                    SVToggle("Keep up", isOn: $keepUp, hint: "A new line replaces what the voice hasn't said yet, so it always talks about what's happening now.")
                        .onChange(of: keepUp) { _, v in LiveVoice.keepUp = v }
                } header: {
                    SVHeader("Choose a voice: double tap one to hear it")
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
