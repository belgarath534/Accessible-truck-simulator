import AVFoundation
import UIKit
import SimCore

/// Self-voiced mode: the whole game without VoiceOver. A see-through layer on top of the app listens
/// to VoiceOver-style gestures and speaks what's on screen with the game's own voice:
///
/// - one-finger swipe right or left: next or previous item; drag a finger: what's under it
/// - double tap: press the item; swipe up or down: change an adjustable value
/// - two-finger swipe left or two-finger scrub: back; three-finger swipes: scroll
/// - two-finger swipe up: read the whole screen; two-finger tap: stop speaking
/// - paused drive: two-finger swipe up or down, or two-finger double tap, resumes
///
/// While driving the layer steps aside and the game's own driving gestures work as always.
/// It turns itself on only when the setting is on and VoiceOver is off.
final class SelfVoice: NSObject {
    static let shared = SelfVoice()

    /// The Settings switch.
    var enabled = false { didSet { update() } }
    /// The driving screen is live (not paused, not finished): every touch goes to the game.
    var driving = false {
        didSet {
            guard driving != oldValue else { return }
            layer?.passThrough = driving
            if !driving { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.refresh(announceChange: true) } }
        }
    }
    /// Where the keyboard is, while it's up (touches there go to it).
    private(set) var keyboardFrame: CGRect = .zero {
        didSet { (window as? PassThroughWindow)?.keyboardFrame = keyboardFrame }
    }

    /// A text field was double tapped.
    func startedTyping() {
        speaker.say("Editing. The keyboard is in the bottom half of the screen; type or use dictation. Each letter is said back. Two-finger swipe left when you're done.")
    }

    /// Says back what was typed into a text field.
    func echoTyping(old: String, new: String, editing: Bool) {
        guard editing, isActive else { return }
        if new.count > old.count, new.hasPrefix(old) {
            let added = String(new.dropFirst(old.count))
            speaker.say(added == " " ? "space" : added)
        } else if new.count < old.count, old.hasPrefix(new) {
            speaker.say("deleted " + String(old.dropFirst(new.count)))
        } else if new != old {
            speaker.say(new.isEmpty ? "empty" : new)
        }
    }

    /// Set while a drive is paused: resumes it.
    var resume: (() -> Void)?

    var isActive: Bool { enabled && !UIAccessibility.isVoiceOverRunning }

    let speaker = SelfVoiceSpeaker()
    private var window: UIWindow?
    private var layer: SelfVoiceView?
    private var items: [AXItem] = []
    private var focusKey: String?
    private var signature = ""
    private var timer: Timer?
    private var started = false
    private let haptic = UISelectionFeedbackGenerator()
    /// Says what a button does after its name (like VoiceOver's hints). Off in Settings to hear just names.
    var speakHints: Bool { UserDefaults.standard.object(forKey: "selfVoiceHints") as? Bool ?? true }

    /// Once, at launch.
    func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.update() }
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.update() }
        // The keyboard: touches on it go straight to it, so you can type (or dictate).
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                                               queue: .main) { [weak self] n in
            let f = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
            self?.keyboardFrame = f.minY >= UIScreen.main.bounds.maxY - 1 ? .zero : f
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            guard let self, self.keyboardFrame != .zero else { return }
            self.keyboardFrame = .zero
            if self.window != nil { self.speaker.say("Keyboard closed.") }
        }
        update()
    }

    /// Says something: through the self-voice when it's on, otherwise to VoiceOver.
    static func announce(_ text: String) {
        if shared.isActive { shared.speaker.say(text) } else { UIAccessibility.post(notification: .announcement, argument: Announcer.voiceOverText(tr(text))) }
    }

    private func update() {
        if isActive { install() } else { uninstall() }
    }

    // MARK: The layer

    private var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ??
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    private func install() {
        guard window == nil, let scene else { return }
        let w = PassThroughWindow(windowScene: scene)
        w.windowLevel = .alert + 20
        let vc = UIViewController()
        let view = SelfVoiceView()
        view.owner = self
        view.passThrough = driving
        vc.view = view
        w.rootViewController = vc
        w.isHidden = false
        window = w
        layer = view
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in self?.refresh(announceChange: true) }
        speaker.say("Self-voicing on. Swipe right and left to move, double tap to choose.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.refresh(announceChange: false) }
    }

    private func uninstall() {
        timer?.invalidate()
        timer = nil
        window?.isHidden = true
        window = nil
        layer = nil
        items = []
        speaker.stop()
    }

    private var appWindows: [UIWindow] {
        (scene?.windows ?? []).filter { $0 !== window && !(String(describing: type(of: $0)).contains("Keyboard")) }
    }

    // MARK: Reading the screen

    /// An alert on top, if there is one.
    private var alert: UIAlertController? { topController() as? UIAlertController }

    /// What's on the screen now: an alert's title and buttons, the self-voiced screen on top, or, for a screen
    /// that isn't self-voiced, whatever UIKit shows.
    private func currentItems() -> [AXItem] {
        if let alert { return SVAlerts.items(alert) }
        let registered = SVRegistry.shared.items()
        if !registered.isEmpty { return registered }
        return AXCollector.items(in: appWindows)
    }

    /// Which screen is showing: an alert, or the self-voiced screen on top.
    private var screenID: String {
        if let alert { return "alert:" + (alert.title ?? "") }
        return SVRegistry.shared.top?.id.uuidString ?? "none"
    }

    /// The name said when a screen opens.
    private var screenName: String? { alert == nil ? SVRegistry.shared.top?.name : nil }

    /// Reads the screen again. A different screen (a new page, an alert) is announced, like VoiceOver does.
    func refresh(announceChange: Bool) {
        guard window != nil, !driving else { return }
        items = currentItems()
        let sig = screenID
        if sig != signature {
            let changed = !signature.isEmpty
            signature = sig
            if changed || focusKey == nil, announceChange || focusKey == nil {
                // A new screen: say its name, then start at the top.
                focusKey = items.first?.key
                let name = screenName.map { $0 + ". " } ?? ""
                if let first = items.first {
                    land(on: first, interrupt: true, prefix: name)
                } else {
                    speaker.say(name + "This screen doesn't read by itself yet. Two-finger swipe left to go back.")
                }
            }
        }
        if let key = focusKey, !items.contains(where: { $0.key == key }), let first = items.first {
            focusKey = first.key
        }
        layer?.focusFrame = focused?.frame
    }

    private var focusIndex: Int? { items.firstIndex { $0.key == focusKey } }
    private var focused: AXItem? { focusIndex.map { items[$0] } }

    private func land(on item: AXItem, interrupt: Bool = true, prefix: String = "") {
        focusKey = item.key
        layer?.focusFrame = item.frame
        haptic.selectionChanged()
        speaker.say(prefix + item.spoken + (item.hint.isEmpty || !speakHints ? "" : ". " + item.hint), interrupt: interrupt)
        reveal(item)
    }

    // MARK: Gestures

    func move(_ step: Int) {
        items = currentItems()
        guard !items.isEmpty else { speaker.say("Nothing here."); return }
        let index = focusIndex ?? (step > 0 ? -1 : items.count)
        let next = index + step
        if items.indices.contains(next) { land(on: items[next]); return }
        // Past the end of what's loaded: scroll a page and look again (long lists load as they scroll).
        let before = items.map(\.key)
        if scrollPage(forward: step > 0, near: focused) {
            items = currentItems()
            if let current = focusKey, let i = items.firstIndex(where: { $0.key == current }), items.indices.contains(i + step) {
                land(on: items[i + step]); return
            }
            if let fresh = (step > 0 ? items : items.reversed()).first(where: { !before.contains($0.key) }) {
                land(on: fresh); return
            }
        }
        boundary()
        speaker.say(step > 0 ? "End." : "Top.", interrupt: true)
    }

    func explore(at point: CGPoint) {
        items = currentItems()
        let hits = items.filter { $0.frame.contains(point) }
        guard let hit = hits.min(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
              hit.key != focusKey else { return }
        land(on: hit)
    }

    func activate() {
        refreshItemsKeepingFocus()
        guard let item = focused else { move(1); return }
        speaker.stop()
        var done = item.element.accessibilityActivate()
        if !done, let control = item.element as? UIControl {
            control.sendActions(for: .touchUpInside)
            done = true
        }
        if !done { tapByHand(item) }
        // The screen may change: look again soon, and say the new value of a switch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.items = self.currentItems()
            if self.screenID == self.signature, let same = self.items.first(where: { $0.label == item.label && $0.frame == item.frame }) {
                self.focusKey = same.key
                if same.value != item.value { self.speaker.say(same.value.isEmpty ? same.spoken : same.value) }
            } else {
                self.refresh(announceChange: true)
            }
        }
    }

    func adjust(up: Bool) {
        refreshItemsKeepingFocus()
        guard let item = focused else { return }
        guard item.isAdjustable else { speaker.say("Not adjustable."); return }
        if up { item.element.accessibilityIncrement() } else { item.element.accessibilityDecrement() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            self.items = self.currentItems()
            if let now = self.items.first(where: { $0.label == item.label }) {
                self.focusKey = now.key
                self.speaker.say(now.value.isEmpty ? now.label : now.value, interrupt: true)
            }
        }
    }

    func back() {
        speaker.stop()
        if let resume { resume(); return }
        // Typing: close the keyboard first.
        if keyboardFrame != .zero {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            return
        }
        // An alert: its Cancel (or only) button.
        if let alert {
            if let cancel = alert.actions.first(where: { $0.style == .cancel }) ?? (alert.actions.count == 1 ? alert.actions.first : nil) {
                SVAlerts.press(cancel, in: alert)
                afterBack()
            } else {
                boundary()
                speaker.say("Choose one of the buttons.")
            }
            return
        }
        refreshItemsKeepingFocus()
        // The escape action first (what VoiceOver's scrub does), on the item and everything that holds it.
        var target: NSObject? = focused?.element
        while let t = target {
            if t.accessibilityPerformEscape() { afterBack(); return }
            target = (t as? UIView)?.superview ?? SelfVoice.container(of: t)
        }
        // Then the app's own navigation: a cover on top closes, or the page goes back.
        if let top = topController(), let nav = deepestNavigation(top), nav.viewControllers.count > 1 {
            nav.popViewController(animated: true); afterBack(); return
        }
        if let top = topController(), top.presentingViewController != nil {
            top.dismiss(animated: true); afterBack(); return
        }
        boundary()
        speaker.say("Can't go back from here.")
    }

    private func afterBack() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.refresh(announceChange: true) }
    }

    func magicTap() {
        if let resume { resume(); return }
        activate()
    }

    func twoFingerVertical(up: Bool) {
        if let resume { resume(); return }
        items = currentItems()
        let start = up ? 0 : (focusIndex ?? 0)
        let text = items[min(start, items.count)...].prefix(40).map(\.spoken).joined(separator: ". ")
        speaker.say(text.isEmpty ? "Nothing here." : text, interrupt: true)
    }

    func scroll(forward: Bool) {
        if scrollPage(forward: forward, near: focused) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self else { return }
                self.items = self.currentItems()
                if let first = self.items.first(where: { self.isOnScreen($0) && !$0.isHeader }) ?? self.items.first {
                    self.land(on: first)
                }
            }
        } else {
            boundary()
            speaker.say(forward ? "End." : "Top.")
        }
    }

    func stopSpeaking() { speaker.stop() }

    // MARK: Helpers

    private func refreshItemsKeepingFocus() {
        items = currentItems()
        if focused == nil, let first = items.first { focusKey = first.key }
    }

    /// The bump you feel at the end of a list, or at the end of a picker's choices.
    func boundaryFeedback() { boundary() }

    private func boundary() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func isOnScreen(_ item: AXItem) -> Bool { UIScreen.main.bounds.intersects(item.frame) }

    /// The view an item lives in (SwiftUI items hang off their hosting view).
    private func view(of element: NSObject?) -> UIView? {
        var e: NSObject? = element
        while let x = e {
            if let v = x as? UIView { return v }
            e = SelfVoice.container(of: x)
        }
        return nil
    }

    private func scrollView(near item: AXItem?) -> UIScrollView? {
        var v = view(of: item?.element)
        while let x = v {
            if let s = x as? UIScrollView, s.isScrollEnabled, s.contentSize.height > s.bounds.height + 1 { return s }
            v = x.superview
        }
        // No item: the biggest scrolling view on the screen.
        let all = appWindows.flatMap { allSubviews($0) }.compactMap { $0 as? UIScrollView }
            .filter { $0.window != nil && !$0.isHidden && $0.contentSize.height > $0.bounds.height + 1 }
        return all.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    private func allSubviews(_ v: UIView) -> [UIView] { v.subviews + v.subviews.flatMap { allSubviews($0) } }

    @discardableResult
    private func scrollPage(forward: Bool, near item: AXItem?) -> Bool {
        guard let s = scrollView(near: item) else { return false }
        let page = s.bounds.height * 0.8
        let minY = -s.adjustedContentInset.top
        let maxY = max(minY, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)
        let target = min(maxY, max(minY, s.contentOffset.y + (forward ? page : -page)))
        guard abs(target - s.contentOffset.y) > 1 else { return false }
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: target), animated: false)
        s.layoutIfNeeded()
        return true
    }

    /// Scrolls so the item is on screen.
    private func reveal(_ item: AXItem) {
        guard !isOnScreen(item) || item.frame.maxY > UIScreen.main.bounds.maxY - 40,
              let s = scrollView(near: item) else { return }
        let r = s.convert(item.frame, from: nil)
        s.scrollRectToVisible(r.insetBy(dx: 0, dy: -40), animated: false)
    }

    /// Last resort for something that doesn't answer to activate: a tap at its middle, for UIKit controls.
    private func tapByHand(_ item: AXItem) {
        let point = CGPoint(x: item.frame.midX, y: item.frame.midY)
        for w in appWindows.reversed() {
            if let hit = w.hitTest(w.convert(point, from: nil), with: nil) {
                var v: UIView? = hit
                while let x = v {
                    if let c = x as? UIControl { c.sendActions(for: .touchUpInside); return }
                    v = x.superview
                }
            }
        }
        speaker.say("That can't be pressed.")
    }

    /// What holds an accessibility element (SwiftUI's elements answer this even though NSObject doesn't declare it).
    static func container(of element: NSObject) -> NSObject? {
        if let el = element as? UIAccessibilityElement { return el.accessibilityContainer as? NSObject }
        let selector = NSSelectorFromString("accessibilityContainer")
        guard element.responds(to: selector) else { return nil }
        return element.perform(selector)?.takeUnretainedValue() as? NSObject
    }

    private func topController() -> UIViewController? {
        var vc = appWindows.first(where: \.isKeyWindow)?.rootViewController ?? appWindows.first?.rootViewController
        while let p = vc?.presentedViewController, !p.isBeingDismissed { vc = p }
        return vc
    }

    private func deepestNavigation(_ vc: UIViewController) -> UINavigationController? {
        var found: UINavigationController?
        func visit(_ c: UIViewController) {
            if let n = c as? UINavigationController, n.view.window != nil { found = n }
            for child in c.children where child.view.window != nil { visit(child) }
        }
        visit(vc)
        return found
    }
}

/// A window that only keeps the touches its layer wants.
final class PassThroughWindow: UIWindow {
    var keyboardFrame: CGRect = .zero

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if keyboardFrame != .zero, keyboardFrame.contains(convert(point, to: nil)) { return nil }
        let hit = super.hitTest(point, with: event)
        return hit === rootViewController?.view && (rootViewController?.view as? SelfVoiceView)?.passThrough == true ? nil : hit
    }
}

/// The see-through layer: reads gestures, and draws a frame around the focused item for anyone watching.
final class SelfVoiceView: UIView {
    weak var owner: SelfVoice?
    var passThrough = false
    var focusFrame: CGRect? { didSet { setNeedsDisplay() } }

    private struct Track { var start: CGPoint; var last: CGPoint; var time: TimeInterval; var reversals = 0; var lastDX: CGFloat = 0 }
    private var tracks: [ObjectIdentifier: Track] = [:]
    private var maxFingers = 0
    private var startTime: TimeInterval = 0
    private var exploring = false
    private var lastTap: (fingers: Int, time: TimeInterval)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isOpaque = false
        // Never read by VoiceOver itself (it's only up when VoiceOver is off).
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ rect: CGRect) {
        guard let f = focusFrame, let window else { return }
        let r = convert(f, from: window.screen.coordinateSpace).insetBy(dx: -3, dy: -3)
        let path = UIBezierPath(roundedRect: r, cornerRadius: 6)
        path.lineWidth = 4
        UIColor.systemYellow.setStroke()
        path.stroke()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if tracks.isEmpty {
            maxFingers = 0
            startTime = touches.first?.timestamp ?? 0
            exploring = false
        }
        for t in touches { tracks[ObjectIdentifier(t)] = Track(start: t.location(in: nil), last: t.location(in: nil), time: t.timestamp) }
        maxFingers = max(maxFingers, tracks.count)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard var tr = tracks[ObjectIdentifier(t)] else { continue }
            let p = t.location(in: nil)
            let dx = p.x - tr.last.x
            if abs(dx) > 8 {
                if tr.lastDX != 0, (dx > 0) != (tr.lastDX > 0) { tr.reversals += 1 }
                tr.lastDX = dx
            }
            tr.last = p
            tracks[ObjectIdentifier(t)] = tr
            // One finger held and moving slowly: explore what's under it.
            if maxFingers == 1, t.timestamp - startTime > 0.25 {
                exploring = true
                owner?.explore(at: p)
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { tracks[ObjectIdentifier(t)] = nil }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        var ended: [Track] = []
        for t in touches {
            if let tr = tracks.removeValue(forKey: ObjectIdentifier(t)) { ended.append(tr) }
        }
        guard tracks.isEmpty, let owner, let tr = ended.first else { return }
        let now = touches.first?.timestamp ?? 0
        let duration = now - startTime
        let dx = tr.last.x - tr.start.x, dy = tr.last.y - tr.start.y
        let distance = hypot(dx, dy)
        let fingers = maxFingers

        if fingers == 2, ended.contains(where: { $0.reversals >= 2 }) { owner.back(); return }
        if distance < 18, duration < 0.35 {
            // A tap: wait a moment to see if it's a double tap.
            if let last = lastTap, last.fingers == fingers, now - last.time < 0.35 {
                lastTap = nil
                if fingers == 1 { owner.activate() } else if fingers == 2 { owner.magicTap() }
            } else {
                lastTap = (fingers, now)
                let stamp = now
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { [weak self] in
                    guard let self, let last = self.lastTap, last.time == stamp else { return }
                    self.lastTap = nil
                    if fingers == 1 { owner.explore(at: tr.start) } else if fingers == 2 { owner.stopSpeaking() }
                }
            }
            return
        }
        guard !exploring, distance >= 40, duration < 0.6 else { return }
        let horizontal = abs(dx) > abs(dy)
        switch (fingers, horizontal) {
        case (1, true): owner.move(dx > 0 ? 1 : -1)
        case (1, false): owner.adjust(up: dy < 0)
        case (2, true): if dx < 0 { owner.back() }
        case (2, false): owner.twoFingerVertical(up: dy < 0)
        case (3, false): owner.scroll(forward: dy < 0)
        default: break
        }
    }
}

/// The self-voice's own voice: the Voice Pack when it's on, otherwise the phone's speech with your VoiceOver
/// voice and rate when you've set them.
final class SelfVoiceSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()

    override init() {
        super.init()
        synth.delegate = self
    }

    /// In the menus, the music gets quieter while the self-voice talks (driving has its own ducking).
    private func duck(_ on: Bool) {
        guard !SelfVoice.shared.driving else { return }
        DispatchQueue.main.async { MusicPlayer.shared.setDucked(on) }
    }

    func say(_ text: String, interrupt: Bool = true) {
        // In the player's language (1.5.1: Turkish). The Voice Pack only speaks English, so other languages use
        // the phone's voice for that language.
        let clean = tr(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !clean.isEmpty else { return }
        duck(true)
        if VoicePack.shared.speaking && !Translator.shared.isTranslating {
            synth.stopSpeaking(at: .immediate)
            LiveVoice.shared.fallback = { [weak self] line in self?.phone(line, interrupt: false) }
            LiveVoice.shared.onIdle = { [weak self] in self?.duck(false) }
            LiveVoice.shared.speak(clean, latest: interrupt)
            return
        }
        phone(clean, interrupt: interrupt)
    }

    private func phone(_ clean: String, interrupt: Bool) {
        if interrupt { synth.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: clean)
        if let language = Translator.shared.voiceLanguage, let voice = AVSpeechSynthesisVoice(language: language) {
            // VoiceOver's voice may be English: use one that speaks the game's language, at VoiceOver's speed.
            u.voice = voice
        } else {
            u.prefersAssistiveTechnologySettings = true
        }
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        LiveVoice.shared.stop()
        duck(false)
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !s.isSpeaking && !LiveVoice.shared.busy { duck(false) }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        if !s.isSpeaking && !LiveVoice.shared.busy { duck(false) }
    }
}
