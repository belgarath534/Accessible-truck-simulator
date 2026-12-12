import AVFoundation
import UIKit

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

    func speak(_ text: String, priority: SpeechPriority = .normal) {
        // The Voice Pack (Kokoro) reads the game in place of the phone's voice or VoiceOver's.
        if VoicePack.shared.speaking && output != .voiceOver {
            let live = LiveVoice.shared
            if priority == .low && live.busy { return }
            onCaption?(text)
            onSpeakingChanged?(true)
            live.onIdle = { [weak self] in self?.onSpeakingChanged?(false) }
            live.fallback = { [weak self] line in self?.speakWithPhone(line, priority: .normal) }
            live.speak(text, latest: priority == .high)
            return
        }
        if output == .voiceOver && UIAccessibility.isVoiceOverRunning {
            let attributed = NSAttributedString(
                string: text,
                attributes: [.accessibilitySpeechQueueAnnouncement: priority != .high]
            )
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
        utterance.prefersAssistiveTechnologySettings = true
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        if VoicePack.shared.speaking { LiveVoice.shared.stop() }
    }
}
