import AVFoundation
import CryptoKit
import SimCore
import UIKit
#if canImport(OnnxRuntimeC) && canImport(MisakiSwift) && os(iOS) && !targetEnvironment(macCatalyst)
import MisakiSwift
import MLX
#endif

/// The Voice Pack: Kokoro running on the iPhone itself, so a natural voice reads everything the game says,
/// in driving and (with self-voicing) in the menus. The same engine as Dungeon Descent's Lewis.
///
/// The model (Kokoro-82M, Apache 2.0, 326 MB) is downloaded once when the player asks for it, checked
/// against its SHA-256, and kept in Application Support. The voices (half a megabyte each) ship with the
/// game, so the player can pick one. Speech falls back to the phone's own voice if anything goes wrong.
final class VoicePack: NSObject, ObservableObject {
    static let shared = VoicePack()

    /// Kokoro v1.0 as ONNX: first from Dungeon Descent's copy (a release file on its public repository),
    /// then from kokoro-onnx's own release. Checked against its SHA-256 either way.
    static let modelURLs = [
        URL(string: "https://github.com/belgarath534/dungeon-descent-ios/releases/download/voice-pack-v1/kokoro-v1.0.onnx")!,
        URL(string: "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx")!,
    ]
    static let modelSHA256 = "7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5"
    static let modelBytes: Int64 = 325_532_387

    struct Voice: Identifiable, Hashable {
        let id: String
        let name: String
        let about: String
        /// British voices need British pronunciation.
        var british: Bool { id.hasPrefix("b") }
    }

    static let voices: [Voice] = [
        Voice(id: "bm_lewis", name: "Lewis", about: "British man, the Dungeon Descent narrator"),
        Voice(id: "bm_george", name: "George", about: "British man"),
        Voice(id: "bf_emma", name: "Emma", about: "British woman"),
        Voice(id: "am_michael", name: "Michael", about: "American man"),
        Voice(id: "am_fenrir", name: "Fenrir", about: "American man, deeper"),
        Voice(id: "am_puck", name: "Puck", about: "American man, lively"),
        Voice(id: "af_heart", name: "Heart", about: "American woman, the clearest voice"),
        Voice(id: "af_bella", name: "Bella", about: "American woman"),
        Voice(id: "am_santa", name: "Santa", about: "for the holidays"),
    ]

    enum State: Equatable {
        case unsupported, notDownloaded, downloading(Double), checking, ready, failed(String)
    }

    @Published private(set) var state: State = .notDownloaded
    /// What happened the last time the voice tried to speak, when something went wrong.
    @Published var report: String?
    /// The Voice Pack reads the game instead of the phone's voice.
    @Published var on = UserDefaults.standard.bool(forKey: "voicePackOn") {
        didSet {
            UserDefaults.standard.set(on, forKey: "voicePackOn")
            if on && state == .ready { LiveVoice.shared.preload() } else { LiveVoice.shared.stop(); LiveVoice.shared.unload() }
        }
    }
    @Published var voiceID = UserDefaults.standard.string(forKey: "voicePackVoice") ?? "bm_lewis" {
        didSet {
            UserDefaults.standard.set(voiceID, forKey: "voicePackVoice")
            LiveVoice.shared.voiceChanged()
        }
    }

    var voice: Voice { Self.voices.first { $0.id == voiceID } ?? Self.voices[0] }

    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var source = 0
    private var lastAnnounced = 0

    static var supported: Bool {
        #if canImport(OnnxRuntimeC) && canImport(MisakiSwift) && os(iOS) && !targetEnvironment(macCatalyst)
        return true
        #else
        return false
        #endif
    }

    static var modelFile: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoicePack", isDirectory: true)
        return dir.appendingPathComponent("kokoro-v1.0.onnx")
    }

    override init() {
        super.init()
        refresh()
        // Low on memory: let the voice go (it loads again when needed) rather than have iOS close the game.
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil,
                                               queue: .main) { _ in LiveVoice.shared.stop(); LiveVoice.shared.unload() }
        if on && state == .ready {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { LiveVoice.shared.preload() }
        }
    }

    func refresh() {
        if !Self.supported { state = .unsupported; return }
        let size = (try? FileManager.default.attributesOfItem(atPath: Self.modelFile.path)[.size] as? Int64) ?? nil
        state = size == Self.modelBytes ? .ready : .notDownloaded
    }

    /// The Voice Pack speaks right now.
    var speaking: Bool { state == .ready && on }

    // MARK: Download

    func download() {
        guard Self.supported, task == nil else { return }
        state = .downloading(0)
        lastAnnounced = 0
        source = 0
        start()
        SelfVoice.announce("Downloading the Voice Pack, 326 megabytes. You can keep playing.")
    }

    private func start() {
        session?.invalidateAndCancel()
        let s = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
        session = s
        let t = s.downloadTask(with: Self.modelURLs[source])
        task = t
        t.resume()
    }

    func cancel() {
        task?.cancel()
        task = nil
        refresh()
        SelfVoice.announce("Download cancelled.")
    }

    func delete() {
        LiveVoice.shared.stop()
        LiveVoice.shared.unload()
        try? FileManager.default.removeItem(at: Self.modelFile)
        on = false
        refresh()
        SelfVoice.announce("Voice Pack deleted. 326 megabytes freed.")
    }

    fileprivate func finished(_ tmp: URL) {
        state = .checking
        let dest = Self.modelFile
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = Self.sha256(of: tmp) == Self.modelSHA256
            if ok {
                var dir = dest.deletingLastPathComponent()
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: dest)
                try? FileManager.default.moveItem(at: tmp, to: dest)
                var rv = URLResourceValues()
                rv.isExcludedFromBackup = true
                try? dir.setResourceValues(rv)
            } else {
                try? FileManager.default.removeItem(at: tmp)
            }
            DispatchQueue.main.async {
                self.task = nil
                if ok {
                    self.refresh()
                    self.on = true
                    LiveVoice.shared.speak("The Voice Pack is ready. I'm \(self.voice.name), and I'll read the game to you. You can pick another voice in Settings.", test: true)
                } else {
                    self.state = .failed("The download was damaged. Please try again.")
                    SelfVoice.announce("The download was damaged. Please try again.")
                }
            }
        }
    }

    static func sha256(of url: URL) -> String {
        guard let h = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try? h.read(upToCount: 4 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    fileprivate func progress(_ p: Double) {
        state = .downloading(p)
        let pct = Int(p * 100)
        if pct >= lastAnnounced + 25 && pct < 100 {
            lastAnnounced = pct - pct % 25
            SelfVoice.announce("Voice Pack \(lastAnnounced) percent.")
        }
    }

    fileprivate func failed(_ message: String) {
        task = nil
        if source + 1 < Self.modelURLs.count {
            source += 1
            state = .downloading(0)
            start()
            return
        }
        state = .failed(message)
        SelfVoice.announce("The Voice Pack download stopped: \(message)")
    }
}

extension VoicePack: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The temporary file disappears when this returns: keep it first.
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent("voicepack-\(UUID().uuidString)")
        try? FileManager.default.moveItem(at: location, to: keep)
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200 { finished(keep) } else { try? FileManager.default.removeItem(at: keep); failed("the server answered \(status).") }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : VoicePack.modelBytes
        progress(Double(totalBytesWritten) / Double(total))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, (error as NSError).code != NSURLErrorCancelled else { return }
        failed(error.localizedDescription)
    }
}

/// The voice, live: turns text into speech on the iPhone a sentence at a time, and plays each sentence as
/// soon as it's ready. Used on the main thread; the model itself runs on its own thread.
final class LiveVoice {
    static let shared = LiveVoice()

    /// Every bit of the model runs on this one thread: MLX keeps its streams per thread, and the model needs
    /// far more stack than a dispatch queue's (Dungeon Descent's first Voice Pack build crashed there).
    private let worker = VoiceWorker()
    private var queue: [Data] = []
    private var player: AVAudioPlayer?
    private var playing = false
    /// Bumped to drop sentences still waiting (a newer line replaces them).
    private var generation = 0 { didSet { liveGeneration.withLock { $0 = generation } } }
    /// The same number, for the worker thread: it skips lines that were replaced before it got to them,
    /// so swiping through a menu doesn't leave the voice saying old items one by one.
    private let liveGeneration = NSLockedValue(0)
    private var pending = 0
    /// Lines already made, so menus read instantly the second time through.
    private let spoken = NSLockedValue(SpokenCache())
    /// Cached audio depends on the voice and the speed.
    private static var cacheKey: String { "\(VoicePackSettingsSnapshot.voice.id)|\(speed)|" }
    private let openedAt = Date()
    /// Called when everything has been said (the radio stops ducking).
    var onIdle: (() -> Void)?
    /// Says a line with the phone's voice when the Voice Pack can't (set by whoever speaks).
    var fallback: ((String) -> Void)?

    /// Talking or about to.
    var busy: Bool { playing || pending > 0 }

    static let speeds: [(Float, String)] = [(1.0, "Normal"), (1.2, "Faster"), (1.4, "Fast"), (1.65, "Very fast")]
    static var speed: Float {
        get { let v = UserDefaults.standard.float(forKey: "voicePackSpeed"); return v > 0 ? v : 1.1 }
        set { UserDefaults.standard.set(newValue, forKey: "voicePackSpeed") }
    }
    /// How loud the Voice Pack is, 0 to 1. Above half it's boosted past full scale (with a soft limiter), so it can be
    /// heard over the radio and rain; the phone's own voice can't be made louder than full.
    static var voiceVolume: Double {
        get { UserDefaults.standard.object(forKey: "voicePackVolume") as? Double ?? 0.8 }
        set { UserDefaults.standard.set(newValue, forKey: "voicePackVolume") }
    }
    /// Keep up: a new line replaces what hasn't been said yet, so the voice talks about what's happening now.
    static var keepUp: Bool {
        get { UserDefaults.standard.object(forKey: "voicePackKeepUp") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "voicePackKeepUp") }
    }

    #if canImport(OnnxRuntimeC) && canImport(MisakiSwift) && os(iOS) && !targetEnvironment(macCatalyst)
    private var session: OrtRunner?
    private var g2p: EnglishG2P?
    private var g2pBritish: Bool?
    private var voice: [Float] = []
    private var voiceLoaded = ""
    private var vocab: [String: Int64] = [:]
    #endif

    private init() {}

    func preload() { worker.run { [weak self] in _ = self?.loadIfNeeded() } }

    func voiceChanged() { worker.run { [weak self] in _ = self?.loadIfNeeded() } }

    /// Says `text`. `latest`: drop what hasn't been said yet and say this now. `test`: speak even right after
    /// launch (the "Hear this voice" button).
    func speak(_ text: String, latest: Bool = false, test: Bool = false, queued: Bool = false) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        // Not while the first screen is still being drawn (Dungeon Descent's crash report).
        guard test || Date().timeIntervalSince(openedAt) > 4 else { fallback?(clean); return }
        // `queued`: the next part of the same answer (a three-finger tap says several lines): never cut the first.
        if latest || (Self.keepUp && !test && !queued && busy) { stop() }
        let gen = generation
        let parts = Self.sentences(clean)
        let volume = Float(min(1, (UserDefaults.standard.object(forKey: "volume") as? Double ?? 0.9) * 1.1))
        let gain = Float(Self.voiceVolume * 2)
        // Already said before (a menu item swiped past earlier): play it right away, without waiting
        // for the voice thread, which may still be busy making the line that was just replaced.
        let key = Self.cacheKey
        let cached = parts.map { p in spoken.withLock { $0.lookup(key + p) } }
        if cached.allSatisfy({ $0 != nil }) {
            for samples in cached { if let samples { queue.append(Self.wav(samples, gain: gain)) } }
            if !playing { next(volume: volume) }
            return
        }
        pending += parts.count
        worker.run { [weak self] in
            for p in parts {
                guard let self else { return }
                if self.liveGeneration.withLock({ $0 }) != gen {
                    DispatchQueue.main.async { self.pending -= 1; self.idleIfDone() }
                    continue
                }
                var (samples, problem) = (self.spoken.withLock { $0.lookup(key + p) }, "")
                if samples == nil {
                    (samples, problem) = self.render(p)
                    if let samples, p.count <= 100 { self.spoken.withLock { $0.store(key + p, samples) } }
                }
                DispatchQueue.main.async {
                    self.pending -= 1
                    VoicePack.shared.report = samples == nil ? "The voice couldn't speak: \(problem)." : nil
                    guard gen == self.generation else { self.idleIfDone(); return }
                    guard let samples, !samples.isEmpty else {
                        self.fallback?(p)
                        self.idleIfDone()
                        return
                    }
                    self.queue.append(Self.wav(samples, gain: gain))
                    if !self.playing { self.next(volume: volume) }
                }
            }
        }
    }

    func stop() {
        generation += 1
        queue = []
        player?.stop()
        player = nil
        playing = false
    }

    /// Frees the model's memory (about 330 MB).
    func unload() {
        spoken.withLock { $0 = SpokenCache() }
        worker.run {
            #if canImport(OnnxRuntimeC) && canImport(MisakiSwift) && os(iOS) && !targetEnvironment(macCatalyst)
            self.session = nil
            self.g2p = nil
            self.g2pBritish = nil
            MLX.GPU.clearCache()
            #endif
        }
    }

    private func idleIfDone() {
        if !busy { onIdle?() }
    }

    private func next(volume: Float) {
        guard !queue.isEmpty else { playing = false; idleIfDone(); return }
        playing = true
        let data = queue.removeFirst()
        guard let p = try? AVAudioPlayer(data: data) else { next(volume: volume); return }
        p.volume = volume
        player = p
        p.play()
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + p.duration + 0.1) { [weak self] in
            guard let self, gen == self.generation else { return }
            self.next(volume: volume)
        }
    }

    /// 16-bit mono WAV at 24 kHz, made `gain` times louder. Loud peaks are rounded off (tanh) instead of clipped,
    /// so a boosted voice stays clear.
    static func wav(_ samples: [Float], gain: Float = 1) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(24000); u32(48000); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(bytes)
        var pcm = [Int16](repeating: 0, count: samples.count)
        for i in samples.indices {
            var x = samples[i] * gain
            if gain > 1 { x = tanh(x) }
            pcm[i] = Int16(max(-1, min(1, x)) * 32767)
        }
        pcm.withUnsafeBufferPointer { d.append(Data(buffer: $0)) }
        return d
    }

    #if canImport(OnnxRuntimeC) && canImport(MisakiSwift) && os(iOS) && !targetEnvironment(macCatalyst)
    /// The model, the chosen voice, the phoneme alphabet and the pronunciation engine, loaded once (on the
    /// voice thread). Nil, or why not.
    private func loadIfNeeded() -> String? {
        let wanted = VoicePackSettingsSnapshot.voice
        if session == nil {
            let file = VoicePack.modelFile
            guard FileManager.default.fileExists(atPath: file.path) else { return "the Voice Pack file is missing; download it again" }
            guard let aurl = Bundle.main.url(forResource: "kokoro-vocab", withExtension: "json"),
                  let adata = try? Data(contentsOf: aurl),
                  let table = try? JSONDecoder().decode([String: Int64].self, from: adata) else { return "the phoneme alphabet is missing from the game" }
            // The pronunciation engine's fallback for unknown words runs on MLX: the CPU only (the GPU made
            // static and crashed in Dungeon Descent).
            Device.setDefault(device: .cpu)
            MLX.GPU.set(cacheLimit: 0)
            do {
                session = try OrtRunner(modelPath: file.path,
                                        threads: Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount))))
            } catch {
                return "the voice model didn't open: \(String(describing: error).prefix(160))"
            }
            vocab = table
        }
        if voiceLoaded != wanted.id {
            guard let vurl = Bundle.main.url(forResource: wanted.id, withExtension: "voice"),
                  let data = try? Data(contentsOf: vurl) else { return "\(wanted.name)'s voice file is missing from the game" }
            let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            guard floats.count == 510 * 256 else { return "\(wanted.name)'s voice file is the wrong size" }
            voice = floats
            voiceLoaded = wanted.id
        }
        if g2pBritish != wanted.british {
            g2p = Device.withDefaultDevice(.cpu) { EnglishG2P(british: wanted.british) }
            g2pBritish = wanted.british
        }
        return nil
    }
    #else
    private func loadIfNeeded() -> String? { "the Voice Pack only runs on iPhone and iPad" }
    #endif

    /// One sentence of speech (24 kHz), made on the voice thread: the samples, or nil and why not.
    private func render(_ text: String) -> ([Float]?, String) {
        #if canImport(OnnxRuntimeC) && canImport(MisakiSwift) && os(iOS) && !targetEnvironment(macCatalyst)
        if let problem = loadIfNeeded() { return (nil, problem) }
        guard let session, let g2p else { return (nil, "the voice engine didn't start") }
        // Numbers and money in words first: the pronunciation engine reads digits badly.
        let spoken = SpeechText.spellNumbers(text)
        let phonemes = Device.withDefaultDevice(.cpu) { g2p.phonemize(text: spoken).0 }
        var tokens: [Int64] = phonemes.unicodeScalars.compactMap { vocab[String($0)] }
        if tokens.count > 510 { tokens = Array(tokens.prefix(510)) }
        guard !tokens.isEmpty else { return (nil, "no sounds to say for this line") }
        // The voice's style for this many phonemes: row n - 1.
        let row = min(tokens.count, 510) - 1
        let style = Array(voice[(row * 256)..<(row * 256 + 256)])
        let raw: [Float]
        do {
            raw = try session.speak(ids: [0] + tokens + [0], style: style, speed: LiveVoice.speed)
        } catch {
            MLX.GPU.clearCache()
            return (nil, "the engine stopped with an error: \(String(describing: error).prefix(160))")
        }
        MLX.GPU.clearCache()
        guard !raw.isEmpty else { return (nil, "the engine made no sound") }
        var samples = raw.map { $0.isFinite ? $0 : 0 }
        let peak = samples.map { abs($0) }.max() ?? 0
        guard peak > 0.0001 else { return (nil, "the engine made only silence") }
        // Louder than full scale: brought down to normal speech level instead of distorting.
        if peak > 1 { let k = 0.9 / peak; samples = samples.map { $0 * k } }
        return (samples, "")
        #else
        return (nil, "the Voice Pack only runs on iPhone and iPad")
        #endif
    }

    /// Sentences, with emoji and symbols the voice can't say taken out.
    static func sentences(_ s: String) -> [String] {
        let spoken = String(s.unicodeScalars.filter { !$0.properties.isEmojiPresentation && !($0.properties.isEmoji && $0.value > 0x2000) })
        var out: [String] = []
        var cur = ""
        for w in spoken.split(whereSeparator: { $0 == " " || $0 == "\n" }) {
            cur += (cur.isEmpty ? "" : " ") + w
            if let c = w.last, ".!?".contains(c), cur.count > 12 { out.append(cur); cur = "" }
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur) }
        // Very long sentences are split again: the model has a token limit.
        return out.flatMap { $0.count > 220 ? $0.split(separator: ",").map(String.init) : [$0] }
    }
}

/// The last 150 short lines the Voice Pack made, newest kept.
struct SpokenCache {
    private var items: [String: [Float]] = [:]
    private var order: [String] = []
    private let limit = 150

    mutating func lookup(_ key: String) -> [Float]? {
        guard let v = items[key] else { return nil }
        if let i = order.firstIndex(of: key) { order.remove(at: i); order.append(key) }
        return v
    }

    mutating func store(_ key: String, _ samples: [Float]) {
        if items[key] == nil { order.append(key) }
        items[key] = samples
        while order.count > limit { items[order.removeFirst()] = nil }
    }
}

/// The chosen voice, readable from the voice thread.
enum VoicePackSettingsSnapshot {
    static var voice: VoicePack.Voice {
        let id = UserDefaults.standard.string(forKey: "voicePackVoice") ?? "bm_lewis"
        return VoicePack.voices.first { $0.id == id } ?? VoicePack.voices[0]
    }
}

/// One long-lived thread with a large stack that runs jobs in order.
/// A value shared between the main thread and the voice worker.
final class NSLockedValue<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func withLock<R>(_ body: (inout T) -> R) -> R {
        lock.lock(); defer { lock.unlock() }
        return body(&value)
    }
}

final class VoiceWorker: Thread, @unchecked Sendable {
    private let cond = NSCondition()
    private var jobs: [() -> Void] = []

    override init() {
        super.init()
        name = "trucksim.voicepack"
        stackSize = 32 * 1024 * 1024
        qualityOfService = .userInitiated
        start()
    }

    func run(_ job: @escaping () -> Void) {
        cond.lock()
        jobs.append(job)
        cond.signal()
        cond.unlock()
    }

    override func main() {
        while true {
            cond.lock()
            while jobs.isEmpty { cond.wait() }
            let job = jobs.removeFirst()
            cond.unlock()
            autoreleasepool { job() }
        }
    }
}
