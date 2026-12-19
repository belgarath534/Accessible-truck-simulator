import AVFoundation
import UIKit
import SimCore

enum SpeechPriority {
    /// Skipped if something else is being said (e.g. speed callouts).
    case low
    /// Queued after whatever is being said.
    case normal
    /// Interrupts everything (warnings, things the player asked for).
    case high
}

enum SpeechOutput: String, CaseIterable {
    /// The game speaks with its own synthesizer, using your VoiceOver voice and rate.
    case gameVoice
    /// The game sends announcements to VoiceOver itself (falls back to the game voice if VoiceOver is off).
    case voiceOver
}

final class Announcer: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    var output: SpeechOutput = .gameVoice
    /// Called with true when speech starts and false when it ends (the radio ducks under speech).
    var onSpeakingChanged: ((Bool) -> Void)?
    /// Called with every sentence that is actually spoken, for on-screen captions.
    var onCaption: ((String) -> Void)?
    private var announcementObserver: NSObjectProtocol?

    override init() {
        super.init()
        synthesizer.delegate = self
        announcementObserver = NotificationCenter.default.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.onSpeakingChanged?(false) }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        onSpeakingChanged?(true)
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !s.isSpeaking { onSpeakingChanged?(false) }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        if !s.isSpeaking { onSpeakingChanged?(false) }
    }

    /// Text for a VoiceOver announcement, marked with the game's language so VoiceOver reads it with the right voice.
    static func voiceOverText(_ text: String, queued: Bool? = nil) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [:]
        if let queued { attributes[.accessibilitySpeechQueueAnnouncement] = queued }
        if let language = Translator.shared.voiceLanguage { attributes[.accessibilitySpeechLanguage] = language }
        return NSAttributedString(string: text, attributes: attributes)
    }

    /// Several lines from one action (a three-finger tap says the road ahead, then a toll booth, then the next turn):
    /// the first may interrupt, the rest queue after it instead of cutting it off.
    private var inBatch = false
    private var batchStarted = false

    func batch(_ body: () -> Void) {
        inBatch = true
        batchStarted = false
        body()
        inBatch = false
    }

    func speak(_ text: String, priority: SpeechPriority = .normal) {
        // Everything is spoken in the player's language (1.5.1: Turkish).
        let text = tr(text)
        var priority = priority
        let followUp = inBatch && batchStarted
        if followUp && priority == .high { priority = .normal }
        if inBatch { batchStarted = true }
        // The Voice Pack (Kokoro) reads the game in place of the phone's voice or VoiceOver's. It only speaks English.
        if VoicePack.shared.speaking && output != .voiceOver && !Translator.shared.isTranslating {
            let live = LiveVoice.shared
            if priority == .low && live.busy { return }
            onCaption?(text)
            onSpeakingChanged?(true)
            live.onIdle = { [weak self] in self?.onSpeakingChanged?(false) }
            live.fallback = { [weak self] line in self?.speakWithPhone(line, priority: .normal) }
            live.speak(text, latest: priority == .high, queued: followUp)
            return
        }
        if output == .voiceOver && UIAccessibility.isVoiceOverRunning {
            let attributed = Announcer.voiceOverText(text, queued: priority != .high)
            onSpeakingChanged?(true)
            onCaption?(text)
            UIAccessibility.post(notification: .announcement, argument: attributed)
            return
        }
        speakWithPhone(text, priority: priority, caption: true)
    }

    private func speakWithPhone(_ text: String, priority: SpeechPriority, caption: Bool = false) {
        switch priority {
        case .high:
            synthesizer.stopSpeaking(at: .immediate)
        case .low:
            if synthesizer.isSpeaking { return }
        case .normal:
            break
        }
        if caption { onCaption?(text) }
        let utterance = AVSpeechUtterance(string: text)
        if let language = Translator.shared.voiceLanguage, let voice = AVSpeechSynthesisVoice(language: language) {
            utterance.voice = voice
        } else {
            utterance.prefersAssistiveTechnologySettings = true
        }
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        if VoicePack.shared.speaking { LiveVoice.shared.stop() }
    }
}
